# Giai đoạn 0: Chuẩn bị & Đo mốc trước khi Partition (`CHECKIN`)

## 1. Schema hiện tại của `dbo.CHECKIN` và các ràng buộc liên quan

### Cấu trúc bảng `dbo.CHECKIN`
Trích từ [1_CreateTables.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/1_CreateTables.sql#L243-L251):

| Cột | Kiểu dữ liệu | Null | Ghi chú |
| :--- | :--- | :--- | :--- |
| `MaCheckIn` | `VARCHAR(20)` | `NOT NULL` | Khóa chính (`PK_CHECKIN`) |
| `TGVao` | `DATETIME2(0)` | `NOT NULL` | **Cột dự kiến dùng để phân hoạch** |
| `TGRa` | `DATETIME2(0)` | `NULL` | Thời gian ra |
| `TuDongDong` | `BIT` | `NOT NULL` | Cờ tự động đóng phiên |
| `MaDK` | `VARCHAR(20)` | `NOT NULL` | FK tới `dbo.GOI_DANGKY(MaDK)` |
| `MaTB` | `VARCHAR(20)` | `NOT NULL` | FK tới `dbo.THIETBI(MaTB)` |

### Danh sách Ràng buộc / Foreign Key liên quan
Trích từ [2_AddConstraints.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/2_AddConstraints.sql#L138-L150):

1. **Khóa chính trên `dbo.CHECKIN` (sẽ cần DROP và tạo lại dạng `NONCLUSTERED` khi Partition):**
   - `PK_CHECKIN`: `PRIMARY KEY (MaCheckIn)` *(mặc định hiện tại là `CLUSTERED`)*.
2. **Foreign Key từ bảng khác trỏ tới `dbo.CHECKIN` (bắt buộc phải xử lý/drop trước nếu sửa PK, rồi tạo lại sau):**
   - Bảng `dbo.DIEUCHINH_CHECKIN`: **`FK_DIEUCHINH_CHECKIN_CHECKIN`** — `FOREIGN KEY (MaCheckIn) REFERENCES dbo.CHECKIN(MaCheckIn)`
3. **Foreign Key từ `dbo.CHECKIN` trỏ ra ngoài (không bị ảnh hưởng khi đổi `PK_CHECKIN`, giữ nguyên):**
   - **`FK_CHECKIN_GOI_DANGKY`**: `FOREIGN KEY (MaDK) REFERENCES dbo.GOI_DANGKY(MaDK)`
   - **`FK_CHECKIN_THIETBI`**: `FOREIGN KEY (MaTB) REFERENCES dbo.THIETBI(MaTB)`
4. **Check Constraint trên `dbo.CHECKIN`:**
   - **`CK_CHECKIN_ThoiGian`**: `CHECK (TGRa IS NULL OR TGRa >= TGVao)`

---

## 2. Hướng dẫn kiểm tra & nạp dữ liệu mẫu (nếu chưa đủ)

Sau khi chạy Phần 2 trong [baseline_before.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/baseline_before.sql):
- **Đạt yêu cầu để benchmark:** `TongSoDong >= 300,000` (hoặc vài trăm nghìn dòng trở lên) và `TGVao_NhoNhat` – `TGVao_LonNhat` phủ giai đoạn `2024–2026`.
- **Nếu dữ liệu quá ít hoặc chưa phủ `2024–2026`:** Chạy [GenerateSampleData.py](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/scripts_database/sample_data/GenerateSampleData.py) với tham số mặc định `--members 70000 --invoices-per-member 5` (sẽ sinh khoảng 700.000–1.000.000+ dòng `CHECKIN` trải từ `2024-01-01` đến đầu `2026`):

```bash
# 1. Sinh file CSV (nếu muốn kiểm tra hoặc import thủ công)
python scripts_database/sample_data/GenerateSampleData.py --members 70000 --invoices-per-member 5

# 2. Hoặc sinh và nạp trực tiếp vào SQL Server (cần cài pyodbc)
python scripts_database/sample_data/GenerateSampleData.py \
  --members 70000 \
  --invoices-per-member 5 \
  --load \
  --connection-string "DRIVER={ODBC Driver 17 for SQL Server};SERVER=localhost;DATABASE=FitLifeHub;UID=sa;PWD=<MatKhau>"
```

*(Nếu database đã có sẵn dữ liệu `GEN-*` và muốn nạp thêm đợt 2 để tăng dung lượng mà không trùng khóa, thêm `--id-prefix G2 --member-offset 70000 --output generated_data_g2`.)*

---

## 3. Bảng ghi nhận số liệu mốc (Trước khi Partition)

Kết quả đo thực tế trên container `sql_server` (database `FitLifeHub`):

- **Tổng số dòng `dbo.CHECKIN`:** `473,635`
- **Khoảng thời gian (`MIN(TGVao)` → `MAX(TGVao)`):** `2024-01-03 06:45:00` → `2026-05-13 18:15:00` (29 tháng: `01/2024` – `05/2026`)
- **Trạng thái cache khi đo:** `[x] Warm Cache` / `[ ] Cold Cache (DBCC DROPCLEANBUFFERS)`

| Mã truy vấn | Mô tả ngắn | Logical Reads (`CHECKIN`) | Scan Count (`CHECKIN`) | CPU Time (ms) | Elapsed Time (ms) | Số dòng trả về | Ghi chú |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Q1** | Tổng lượt check-in tháng 05/2025 | 4,665 | 1 | 43 | 42 | 1 | Quét toàn bộ bảng |
| **Q2** | Check-in giờ cao điểm (17h–20h ngày 15/05/2025) | 4,665 | 1 | 39 | 39 | 134 | Quét toàn bộ bảng |
| **Q3** | Lượt check-in theo chi nhánh & khung giờ (06/2025) | 4,665 | 1 | 49 | 48 | 160 | Quét toàn bộ bảng |
| **Q4** | Tần suất thiết bị theo chi nhánh (Quý 1/2025) | 4,665 | 1 | 56 | 56 | 50 | Quét toàn bộ bảng |
| **Q5** | Top 100 lịch sử tập luyện 6 tháng đầu 2025 | 4,901 | 5 | 123 | 47 | 100 | Quét song song toàn bộ bảng |
