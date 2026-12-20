# Góp ý cho code nhóm (FitLifeHub-main, bản ngày 18/12/2026)

> **Cập nhật 20/12/2026:** tất cả các mục dưới đây đã được sửa trong gói hoàn thiện, xem `docs/NHUNG_GI_DA_HOAN_THIEN.md` ở thư mục gốc. Giữ file này để tham khảo.

Mình đã chạy thử toàn bộ script của nhóm trên SQL Server 2022: `database_original/` và `database_optimized/`
(0 → 1 → 2), `database/sample_data/GenerateSampleData.sql` và `scripts_database/sample_data/GenerateSampleData.py`
(70.000 hội viên, seed mặc định). Dưới đây là những gì tìm thấy, xếp theo mức độ.

## 1. Lỗi làm script dừng (cần sửa trước)

| # | File | Lỗi | Cách sửa |
|---|---|---|---|
| 1 | `GenerateSampleData.py`, dòng tạo `GOI_DANGKY` | Ghi `TrangThai` không dấu (`Dang hoat dong`, `Tam ngung`, `Het han`), vi phạm `CK_GOI_DANGKY_TrangThai`. Vì cả lần nạp là một transaction nên rollback hết, CSDL vẫn rỗng. | Đổi thành `("Đang hoạt động", "Tạm ngưng", "Hết hạn")` |
| 2 | `GenerateSampleData.py` (lịch PT) và `database/sample_data/GenerateSampleData.sql` (`TEST-LH-01`) | Ghi `Hoàn thành`, vi phạm `CK_LICHHEN_PT_TrangThai` (chỉ nhận `Đã hoàn thành`) | Đổi mọi chỗ `"Hoàn thành"` thành `"Đã hoàn thành"` |
| 3 | `2_AddConstraints.sql` (cả 3 thư mục) | Chạy bằng `sqlcmd` báo lỗi 1934 ở `UX_HOIVIEN_Email_NotNull` vì filtered index cần `QUOTED_IDENTIFIER ON`. SSMS bật sẵn nên không thấy lỗi. | Thêm `SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON;` ở đầu file |

Sau khi sửa 1 và 2, script Python nạp đủ 25 bảng.

Hai góp ý nhỏ cho script Python:
- `cursor.fast_executemany = False` nên nạp ~3,3 triệu dòng khá chậm. Nếu chậm quá, có thể xuất CSV rồi dùng `BULK INSERT ... WITH (FORMAT='CSV', CHECK_CONSTRAINTS)`.
- `database/` là bản cũ (thiếu 2 CHECK trạng thái so với `database_original/`); nên xóa để tránh chạy nhầm.

## 2. Còn thiếu so với đề và kế hoạch giai đoạn 2

- **Chưa có stored procedure, trigger, function nào**. Các file trong `database/index/` đang rỗng.
- `database_optimized` hiện **giống hệt** `database_original` (chỉ khác tên CSDL): chưa có index, partition hay thay đổi thiết kế vật lý nào.
- Chưa có số liệu đo trước/sau (STATISTICS IO/TIME, execution plan).
- `docs/report_1.tex` mới là khung bìa + mục lục giai đoạn 1.
- Đề yêu cầu 12 chi nhánh, script sinh 10 chi nhánh.

Phần procedure cho ứng dụng đã có trong `db-nhom/` của app (chạy trên đúng schema hiện tại). Bạn làm thiết kế vật lý có thể
lấy `db-nhom/03_app_optimized.sql` làm điểm khởi đầu cho 6 procedure “nóng” và thay index/partition của mình vào.

## 3. Dữ liệu sinh ra chưa đủ tốt để demo và đo

Số liệu trên bộ 70.000 hội viên (seed 20261206):

| Vấn đề | Số lượng | Ảnh hưởng |
|---|---|---|
| Hóa đơn chỉ đến 31/12/2025, check-in đến 4/2026 | 1.991 / 158.175 gói còn hạn ngày 18/12/2026; **0 gói** còn hạn sau 01/03/2027 | Demo check-in, đặt lịch PT không còn hội viên hợp lệ. App tạm bù bằng `04_du_lieu_demo.sql` |
| Không HLV nào có quá 1 dòng `LICHSU_CONGTAC` | 0 lần điều chuyển | Không minh họa được vấn đề 5. App tạm bù 3 lần điều chuyển ngày 15/03/2026 |
| `LICHHEN_PT.MaCN` lấy theo chi nhánh của hội viên, HLV chọn ngẫu nhiên trong 24 người | 233.317 / 259.234 lịch có HLV không công tác tại chi nhánh đó | Hoa hồng theo chi nhánh vô nghĩa (mỗi HLV dạy ở cả 10 chi nhánh) |
| Một HLV bị xếp 2 lịch cùng giờ bắt đầu | 23.671 cặp | Không tạo được unique index chống overbooking |
| Lịch `Đã đặt` nằm trong quá khứ | 77.565 | Nên là `Đã hoàn thành` hoặc `Đã hủy` |
| Số lịch PT chưa hủy + `SoBuoiConLai` vượt `SoBuoiPT` | 28.182 gói | Sai ràng buộc số buổi |
| Check-in ngoài thời hạn gói | 118.835 / 473.635 (25%) | Vi phạm quy tắc check-in |
| Check-in ngoài giờ mở cửa hoặc qua đêm | 46.589 | Vi phạm giờ mở cửa |
| Check-in bằng thiết bị không phải máy quét (`May tap`, `May do than the`) và ở chi nhánh bất kỳ | 378.842 | Báo cáo lấp đầy theo chi nhánh không thực tế |
| `LOYALTY.TongChiTieu12T`/`CHITIEU_KY` sinh ngẫu nhiên, không khớp `HOADON` | toàn bộ 70.000 | Không kiểm chứng được tính hạng |
| Nhật ký tồn kho không khớp số tồn | 450 cặp (chi nhánh, sản phẩm) có tổng nhập − xuất âm | |
| Gói có buổi PT nhưng thuộc dịch vụ Gym/Yoga/Bơi | 15 / 28 gói | Ví dụ có gói Yoga kèm 24 buổi PT |
| Nhiều giá trị không dấu: `ChucVu = Huan luyen vien`, `GOIDICHVU.TrangThai = Dang ban`, `THIETBI.TrangThai = Dang hoat dong`, tên người/chi nhánh | | Procedure phải chấp nhận cả 2 cách ghi. Nên thống nhất có dấu và thêm CHECK |

Gợi ý sửa script Python để dữ liệu dùng được cho demo và đo:
1. Sinh hóa đơn trải đến ngày hiện tại (ví dụ 24 tháng gần nhất tính từ `date.today()`), để có gói còn hạn và check-in gần đây.
2. Mỗi HLV có 1 chi nhánh; lịch PT chọn HLV **của chi nhánh đó tại ngày tập**; khoảng 5–10% HLV có 1 lần điều chuyển giữa kỳ.
3. Không xếp 2 lịch giao nhau cho cùng HLV hoặc cùng hội viên; lịch trước ngày hiện tại thì `Đã hoàn thành`/`Đã hủy`.
4. Check-in chỉ trong thời hạn gói và giờ mở cửa, bằng thiết bị loại máy quét tại một chi nhánh có dịch vụ của gói.
5. Tính `CHITIEU_KY`, `LOYALTY`, `LICHSU_HANG` từ chính các hóa đơn đã thanh toán.
6. 12 chi nhánh như đề.

## 4. Lược đồ (nhắc lại từ kế hoạch giai đoạn 2)

Các điểm dưới đây không chặn app (procedure đã tự suy ra), nhưng làm truy vấn nóng phải nối nhiều bảng.
Đây chính là chỗ bản tối ưu có thể phi chuẩn hóa để lấy điểm thiết kế vật lý:

- `GOI_DANGKY` không có `NgayHetHan`, `MaHV`, `MaDV` → check-in phải đi GOI_DANGKY → CT_HOADON → GOIDICHVU → HOADON.
- `HOADON` không có `MaCN` → doanh thu theo chi nhánh phải suy từ `LICHSU_CONGTAC` của nhân viên lập.
- `CHECKIN` không có `MaHV`, `MaCN` → tìm lượt đang mở của hội viên phải đi qua HOADON.
- `CT_HOANTIEN` không có `MaHD` nên không tham chiếu được dòng hóa đơn (nhóm đã ghi chú trong `2_AddConstraints.sql`).
- Khóa của các bảng lớn (`CHECKIN`, `LICHHEN_PT`, `THANHTOAN`, `NHATKY_TONKHO`) là `VARCHAR(20)`; `BIGINT IDENTITY` sẽ nhỏ và nhanh hơn.
