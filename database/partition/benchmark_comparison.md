# Giai đoạn 4: Kiểm thử & So sánh hiệu năng Trước / Sau khi Partition (`dbo.CHECKIN`)

## 1. Hướng dẫn kiểm tra Partition Elimination bằng Actual Execution Plan

Để chứng minh truy vấn chỉ đọc đúng các partition cần thiết (không quét toàn bộ bảng):

1. Mở [3_TestQueries_Benchmark.sql](file:///Users/macos/Desktop/Na%CC%86m%203/AdvanceDB/FitLifeHub/database/partition/3_TestQueries_Benchmark.sql) trong **SSMS** hoặc **Azure Data Studio**.
2. Bật chế độ **Include Actual Execution Plan**:
   - **SSMS:** Nhấn `Ctrl + M` (hoặc bấm icon *Include Actual Execution Plan* trên thanh công cụ) trước khi nhấn **Execute**.
   - **Azure Data Studio:** Bấm nút **Enable Actual Plan** (hoặc *Explain* / *Run with Actual Plan*).
3. Chạy từng truy vấn (hoặc cả file).
4. Mở tab **Execution Plan**, tìm toán tử **`Clustered Index Seek`** hoặc **`Clustered Index Scan`** trên bảng `dbo.CHECKIN`, bấm chuột phải → **Properties** (hoặc nhấn `F4`) và kiểm tra 2 thuộc tính:
   - **`Actual Partition Count`**: Số lượng partition thực tế đã đọc (kỳ vọng: `1` cho Q1/Q2/Q3/Q6; `3` cho Q4/Q7; `6` cho Q5; và `37` cho Q8).
   - **`Actual Partitions Accessed`**: Danh sách số thứ tự các partition đã được truy cập (ví dụ `20` hoặc `19..21`).
5. Mở tab **Messages** để lấy `logical reads` của `Table 'CHECKIN'` và `elapsed time` của `SQL Server Execution Times`.

> **Lưu ý về `CHECKPOINT` & `DBCC DROPCLEANBUFFERS`:** Script đã đặt sẵn 2 lệnh này trước mỗi truy vấn để xóa buffer pool (*Cold Cache*) giúp so sánh công bằng giữa các lần đo. **Chỉ chạy trên máy test/local**, tuyệt đối không chạy trên hệ thống production.

---

## 2. Bảng so sánh Trước / Sau khi Partition

*(Đo thực tế trên container `sql_server` — database `FitLifeHub`, `473,635` dòng `CHECKIN`. Cả "Trước" và "Sau" đều đo ở trạng thái **Warm Cache** để cùng điều kiện; các truy vấn Q1–Q7 đã dùng `CAST(... AS DATETIME2(0))` khớp kiểu cột `TGVao`.)*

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

> **Lưu ý:** Trước khi bổ sung `CAST(... AS DATETIME2(0))`, việc truyền chuỗi literal `'2025-...'` khiến *Simple Parameterization* gán kiểu `varchar(8000)`, làm Q5 phải quét `Scan count = 19` (`2,664 logical reads`, `120 ms` — chậm hơn baseline `47 ms`). Sau khi ép kiểu đúng `DATETIME2(0)`, Q5 đọc ngược từ Partition `19` lấy ngay `100` dòng đầu (`4 logical reads`, `1 ms`).
