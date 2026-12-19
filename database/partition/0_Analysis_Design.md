# Thiết kế và Đánh giá Partition cho bảng `dbo.CHECKIN` (FitLifeHub)

## 1. Tóm tắt Thiết kế (Bước 1 – Bước 6)

- **Bảng được chọn (Bước 1):** `dbo.CHECKIN` — giải quyết trực tiếp **Vấn đề 1** (nghẽn check-in giờ cao điểm `17h–20h`) và **Vấn đề 3** (bảng log tăng >300.000 dòng/tháng làm chậm báo cáo tỷ lệ lấp đầy phòng tập theo khung giờ/chi nhánh).
- **Cột phân hoạch (Bước 2):** `TGVao` (`DATETIME2(0)`, `NOT NULL`) — xuất hiện trong hầu hết điều kiện lọc thời gian (`WHERE TGVao >= ... AND TGVao < ...`) của các truy vấn tra cứu và thống kê.
- **Chiến lược & Phạm vi (Bước 3):** `RANGE RIGHT` theo từng **tháng**, gồm **36 mốc** từ `'2024-01-01'` đến `'2026-12-01'` (tạo **37 partition**), phù hợp với dữ liệu thực tế `2024-01-03` → `2026-05-13` (`473,635` dòng).
- **Partition Function & Scheme (Bước 4–5):** `PF_CheckIn_Monthly` (`DATETIME2(0)`) và `PS_CheckIn_Monthly` (`ALL TO ([PRIMARY])`; trên production có thể tách thành nhiều `FILEGROUP`).
- **Cài đặt trên SQL Server (Bước 6):** Xem chi tiết tại [1_CreatePartition.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/1_CreatePartition.sql) — chuyển `PK_CHECKIN (MaCheckIn)` sang `NONCLUSTERED` (giữ nguyên FK với `dbo.DIEUCHINH_CHECKIN`) và tạo `CLUSTERED INDEX CIX_CHECKIN_TGVao` trên `(TGVao, MaCheckIn)` gắn vào `PS_CheckIn_Monthly(TGVao)`.

---

## 2. Số liệu kiểm chứng (Bước 7 – Bước 8)

### Phân bố dữ liệu vào các Partition
- Tổng số dòng `dbo.CHECKIN`: `473,635` (`2024-01-03 06:45:00` → `2026-05-13 18:15:00`)
- Số partition có dữ liệu: `29` / `37` (từ Partition 2 `2024-01` đến Partition 30 `2026-05`; Partition 1 `< 2024-01-01` = `0` dòng, Partition 31–37 `>= 2026-06-01` = `0` dòng)
- Số dòng tối thiểu / tối đa / trung bình trên các partition có dữ liệu: `288` (tháng `05/2026`) – `36,125` (tháng `12/2025`), trung bình `16,332` dòng/tháng

### So sánh Trước / Sau khi Partition (Warm Cache)

| Truy vấn | Mô tả ngắn | Logical Reads trước | Logical Reads sau | Elapsed Time trước (ms) | Elapsed Time sau (ms) | Partition truy cập (`Actual Partition Count` / `Partitions Accessed`) |
| :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| **Q1** | Tổng lượt check-in tháng 05/2025 | 4,665 | 212 | 42 | 7 | `2` (`18..19`) |
| **Q2** | Check-in giờ cao điểm (17h–20h ngày 15/05/2025) | 4,665 | 3 | 39 | 0 | `1` (`18`) |
| **Q3** | Lượt check-in theo chi nhánh & khung giờ (06/2025) | 4,665 | 221 | 48 | 31 | `1` (`19`) |
| **Q4** | Tần suất thiết bị theo chi nhánh (Quý 1/2025) | 4,665 | 498 | 56 | 25 | `3` (`14..16`) |
| **Q5** | Top 100 lịch sử tập luyện 6 tháng đầu 2025 | 4,901 | 4 | 47 | 1 | `1` (`19`) |
| **Q6** | Kiểm tra Partition Elimination — Lọc 1 tháng (08/2025) | — | 268 | — | 8 | `1` (`21`) |
| **Q7** | Kiểm tra Partition Elimination — Lọc 1 quý (Quý 3/2025) | — | 807 | — | 41 | `3` (`20..22`) |
| **Q8** | Truy vấn đối chứng — KHÔNG lọc theo `TGVao` | — | 4,874 | — | 54 | `37` (`1..37`) |

*(Số liệu "trước" lấy từ [baseline_before.md](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/baseline_before.md); số liệu "sau" đo thực tế sau khi chạy [1_CreatePartition.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/1_CreatePartition.sql) và [3_TestQueries_Benchmark.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/3_TestQueries_Benchmark.sql) với ép kiểu `CAST(... AS DATETIME2(0))`.)*

---

## 3. Nhận xét Ưu, Nhược điểm & Kết luận (Bước 9)

### 3.1. Ưu điểm
- **Partition Elimination hoạt động triệt để:** Trước khi Partition, các truy vấn lọc theo thời gian (Q1–Q4) đều phải quét toàn bộ **`4,665` trang** của bảng `CHECKIN`. Sau khi Partition (và ép kiểu đúng `DATETIME2(0)`), Q2/Q3/Q6 chỉ đọc **`1` partition**, Q4/Q7 (1 quý) chỉ đọc **`3` partition**, Q1 chỉ đọc **`2` partition** (`18..19` do điều kiện `< '2025-06-01'`).
- **Giảm mạnh I/O (`logical reads`) và thời gian phản hồi:** `Logical reads` của Q1 giảm từ `4,665` → `212` (giảm `95.46%`), Q2 từ `4,665` → `3` (giảm `99.94%`), Q3 từ `4,665` → `221` (giảm `95.26%`), Q4 từ `4,665` → `498` (giảm `89.32%`), và Q5 từ `4,901` → `4` (giảm `99.92%`). `Elapsed time` giảm từ `39–56 ms` xuống còn `0–31 ms`.
- **Dễ lưu trữ/xóa dữ liệu cũ (Archive/Purge):** Khi dữ liệu các năm cũ (ví dụ năm 2024) hết nhu cầu truy vấn nóng, có thể tách ra bảng lịch sử theo từng tháng bằng `SWITCH PARTITION` (sau khi đồng bộ index) thay vì chạy `DELETE` hàng trăm nghìn dòng gây khóa bảng và phình transaction log.
- **Bảo trì theo từng phân vùng:** Có thể `REBUILD` / `REORGANIZE` index hoặc cập nhật thống kê riêng trên các partition mới (tháng hiện tại) mà không ảnh hưởng các partition lịch sử đã ổn định.

### 3.2. Nhược điểm và Đánh đổi
- **`PK_CHECKIN` không *aligned* với partition:** Vì giữ `PK_CHECKIN (MaCheckIn)` là `NONCLUSTERED` trên `[PRIMARY]` để không phải sửa khóa ngoại của `dbo.DIEUCHINH_CHECKIN`, `PK_CHECKIN` không chứa cột phân hoạch `TGVao`. Do đó, muốn dùng `SWITCH PARTITION` để archive dữ liệu cũ thì phải xử lý/gỡ ràng buộc `PK` unaligned này trước.
- **Phải tạo thêm partition định kỳ sau năm 2026:** Hiện `PF_CheckIn_Monthly` mới chia sẵn đến `'2026-12-01'`. Từ năm `2027` trở đi, dữ liệu mới sẽ dồn hết vào partition cuối cùng (Partition 37) nếu DBA không chạy `ALTER PARTITION FUNCTION ... SPLIT RANGE (...)` định kỳ hàng tháng/quý.
- **Không tăng tốc cho truy vấn thiếu cột phân hoạch (Q8):** Truy vấn đối chứng **Q8** (không lọc theo `TGVao`) vẫn phải quét toàn bộ **`37` partition** với `logical reads = 4,874` (cao hơn mức `4,665` trước khi Partition) và `elapsed time = 54 ms`.
- **Trường hợp Q5 (JOIN 4 bảng) trước khi ép đúng kiểu dữ liệu:** Ở lần đo đầu tiên khi Q5 còn dùng chuỗi `'2025-01-01 00:00:00'` (chưa ép `DATETIME2(0)`), `logical reads` giảm từ `4,901` xuống `2,664` nhưng `elapsed time` lại tăng từ `47 ms` lên **`120 ms`** (với `Scan count = 19`). Nguyên nhân thực tế quan sát được từ Execution Plan: SQL Server khi đó chưa khoanh được đúng partition cuối nên phải dò qua `19` partition kết hợp `JOIN` nhiều bảng; sau khi ép kiểu `CAST(... AS DATETIME2(0))` thì Q5 chuyển sang `Clustered Index Seek` đọc ngược đúng Partition `19` lấy `TOP 100` nên chỉ còn `4 logical reads` và `1 ms` *(chưa có file XML plan trước Partition để so sánh từng toán tử ở thời điểm baseline)*.
- **Bài học quan trọng về ép kiểu để kích hoạt Partition Elimination:** Khi viết `WHERE TGVao >= '2025-05-01 00:00:00'`, SQL Server tự động biến chuỗi `'2025-...'` thành tham số kiểu `varchar` rồi mới ép ngầm sang `DATETIME2(0)`. Vì lệch kiểu dữ liệu, bộ tối ưu hóa không dám loại bỏ các partition khác ngay từ đầu (nên vẫn hiện `37` partition). Chỉ cần viết `CAST('2025-05-01 00:00:00' AS DATETIME2(0))` (hoặc khai báo biến `@tuNgay DATETIME2(0)`), SQL Server hiểu ngay đúng kiểu và chỉ mở đúng `1–3` partition cần thiết.
- **Tăng chi phí quản trị:** Cần theo dõi độ lệch dữ liệu giữa các partition, lên lịch job `SPLIT`/`MERGE` và kiểm soát chiến lược index (*aligned* vs *unaligned*).

### 3.3. Kết luận
**Nên** áp dụng Partition theo tháng trên cột `TGVao` cho bảng `dbo.CHECKIN` trong hệ thống FitLifeHub. Giải pháp này phát huy hiệu quả rõ nhất khi bảng `CHECKIN` tăng trưởng liên tục hàng trăm nghìn dòng mỗi tháng và phần lớn truy vấn nghiệp vụ/báo cáo đều lọc theo khoảng thời gian (ngày, khung giờ, tháng, quý). Tuy nhiên, để vận hành ổn định lâu dài, cần kết hợp thêm **Nonclustered Index phù hợp** (ví dụ trên `(MaTB, TGVao)` hoặc `(MaDK, TGVao)`), thiết lập job `SPLIT RANGE` định kỳ cho các tháng sau năm `2026`, và chỉ nên giữ toàn bộ trên `[PRIMARY]` ở môi trường thử nghiệm (production nên tách `FILEGROUP` theo năm/quý).

---

## 4. Danh sách ảnh chụp cần đưa vào báo cáo & vị trí chèn

1. **Ảnh 1 — Kết quả chạy script cài đặt Partition (`1_CreatePartition.sql`):**
   - *Nội dung:* Kết quả query Bước 5 cho thấy `CIX_CHECKIN_TGVao` nằm trên `PS_CheckIn_Monthly` (`37` partition) và 3 `FOREIGN KEY` vẫn còn nguyên vẹn (`BiVoHieuHoa = 0`).
   - *Vị trí chèn:* Mục **Cài đặt Partition trên SQL Server (Bước 6)**.
2. **Ảnh 2 — Bảng phân bố số dòng trên từng Partition (`sys.partitions` / `$PARTITION`):**
   - *Nội dung:* Bảng kết quả số dòng theo từng `partition_number` (từ tháng `01/2024` đến `05/2026`, tổng `473,635` dòng).
   - *Vị trí chèn:* Mục **Kiểm tra phân bố dữ liệu vào các partition (Bước 7)**.
3. **Ảnh 3 — Tab Messages (`STATISTICS IO, TIME`) trước vs. sau Partition cho Q1/Q2/Q3:**
   - *Nội dung:* Chụp rõ dòng `Table 'CHECKIN'. Scan count ..., logical reads ...` của baseline (`4,665`) đặt cạnh kết quả sau khi Partition (`212` cho Q1, `3` cho Q2, `221` cho Q3).
   - *Vị trí chèn:* Mục **Kiểm thử truy vấn & So sánh hiệu năng (Bước 8)**.
4. **Ảnh 4 — Actual Execution Plan & Properties của Q1/Q6 (tháng) và Q7 (quý):**
   - *Nội dung:* Cửa sổ Properties của toán tử `Clustered Index Seek` trên `dbo.CHECKIN` thể hiện `Actual Partition Count = 2` (`18..19`, Q1), `1` (`21`, Q6) và `3` (`20..22`, Q7).
   - *Vị trí chèn:* Mục **Kiểm thử Partition Elimination (Bước 8)**.
5. **Ảnh 5 — Actual Execution Plan của truy vấn đối chứng Q8 (không lọc `TGVao`):**
   - *Nội dung:* Cửa sổ Properties thể hiện truy vấn phải quét toàn bộ các partition (`Actual Partition Count = 37`).
   - *Vị trí chèn:* Mục **Kiểm thử truy vấn đối chứng / Nhận xét hạn chế (Bước 8–9)**.
