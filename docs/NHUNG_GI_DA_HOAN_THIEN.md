# Những gì đã hoàn thiện so với repo nhóm (FitLifeHub-main)

So với bản 18/12/2026; đã merge với bản 20/12/2026 (thêm `database/partition/`). Chi tiết merge ở mục 9.

Gửi cả nhóm để review. Mọi thay đổi đã chạy thử từ đầu trên SQL Server 2022 (cài mới, nạp dữ liệu, chạy app, đo) ngày 20/12/2026.

## 1. Sửa lỗi làm script dừng

| Lỗi | Sửa ở |
|---|---|
| `2_AddConstraints.sql` lỗi 1934 khi chạy bằng sqlcmd/pyodbc (filtered index cần `QUOTED_IDENTIFIER ON`) | Thêm `SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON;` đầu file, cả `database_original` và `database_optimized` |
| Script Python ghi trạng thái không dấu (`Dang hoat dong`), vi phạm CHECK → rollback toàn bộ | Viết lại script, mọi giá trị có dấu đúng CHECK |
| Lịch PT ghi `Hoàn thành` thay vì `Đã hoàn thành` | Như trên |
| Log phình khi nạp ~3 triệu dòng | `0_CreateDatabase.sql` đặt `RECOVERY SIMPLE` |

Thư mục `database/` giữ nguyên. Bộ cài chỉ dùng `database/partition/1_CreatePartition.sql`; các file còn lại ở `database/`
(bản lược đồ cũ thiếu 2 CHECK so với `database_original/`, `index/` rỗng, `GenerateSampleData.sql`) không dùng nữa, nhóm có thể xóa sau.

## 2. Viết lại `scripts_database/sample_data/GenerateSampleData.py` (bản 2)

Giữ nguyên các tham số cũ (`--members`, `--invoices-per-member`, `--seed`, `--id-prefix`, `--member-offset`, `--output`, `--load`,
`--connection-string`, `--batch-size`), thêm `--end-date`, `--months`, `--visits-per-week`, `--no-generate`; `--connection-string`
lặp lại được để nạp cùng dữ liệu vào nhiều CSDL. Nạp bằng `fast_executemany`: khoảng 2 phút mỗi CSDL (bản cũ rất chậm).

Dữ liệu sinh ra đúng nghiệp vụ (kiểm bằng `benchmark/KiemTraDuLieu.sql`, 13/13 kiểm tra đạt):

| Trước (bản 1) | Bây giờ (bản 2) |
|---|---|
| 10 chi nhánh | 12 chi nhánh như đề, tên/địa chỉ có dấu, dịch vụ khác nhau giữa chi nhánh |
| Hóa đơn đến 31/12/2025, 0 gói còn hạn sau 3/2027 | 24 tháng tính đến ngày chạy; khoảng 54.000 gói còn hạn hôm nay |
| Không HLV nào điều chuyển | 11 HLV điều chuyển (3 người giữa tháng trước) + 2 nhân viên khác |
| HLV dạy ở cả 10 chi nhánh, 23.671 cặp trùng giờ | HLV của đúng chi nhánh tại ngày tập, 0 lịch trùng |
| 77.565 lịch “Đã đặt” trong quá khứ | Lịch quá khứ là Đã hoàn thành/Đã hủy; “Đã đặt” chỉ trong 10 ngày tới |
| 25% check-in ngoài thời hạn gói, 10% ngoài giờ mở cửa | 0; check-in bằng cửa quay/máy quét tại chi nhánh có dịch vụ |
| LOYALTY, CHITIEU_KY ngẫu nhiên | Tính từ hóa đơn đã thanh toán; LICHSU_HANG mô phỏng xét hạng khi thanh toán và đầu tháng |
| Hạng Đồng/Bạc/Vàng/Kim cương | Silver/Gold/Platinum như đề (ngưỡng đã chốt: Gold từ 10 triệu, Platinum từ 30 triệu) |
| Tồn kho âm ở 450 cặp | TONKHO = tổng NHATKY_TONKHO (nhập đầu kỳ, nhập bổ sung đầu tháng, xuất bán, nhập trả), không âm |
| Gói Yoga kèm 24 buổi PT | Chỉ gói PT 1-1 có buổi PT (12/24/36 buổi) |

## 3. Thiết kế vật lý cho `database_optimized` (phần còn thiếu lớn nhất)

Partition `CHECKIN` dùng đúng thiết kế của nhóm trong `database/partition/` (`PF_CheckIn_Monthly`, `PS_CheckIn_Monthly`, `CIX_CHECKIN_TGVao`),
chạy ngay sau `0`–`2`. Năm file mới: `4_Partition.sql` (bổ sung cửa sổ trượt cho partition của nhóm), `5_Index.sql`, `6_Function.sql`,
`7_BangTongHop_Job.sql`, `8_Trigger.sql`.
Chi tiết từng vấn đề, lý do chọn và số đo: `docs/THIET_KE_VAT_LY.md`. Tóm tắt:

- Partition `CHECKIN` theo tháng; 21 chỉ mục phụ; 5 function inline; 4 trigger; 3 bảng tổng hợp; job hằng đêm/đầu tháng.
- `database_original` giữ nguyên lược đồ nhóm, không index, làm mốc “trước”.
- Kết quả: check-in 79 → 0,8 ms (10 luồng P95 718 → 6,7 ms), đặt trùng lịch 20/20 → 1/20, thanh toán 101 → 1,2 ms,
  doanh thu 248 → 13 ms, lấp đầy 1.544 → 0,8 ms, hoa hồng 39 → 0,9 ms và đúng chi nhánh.

## 4. Đo trước/sau và minh chứng

- `benchmark/DoHieuNang.py`: đo tự động cả 5 vấn đề, ghi `ket_qua_do.md`.
- `benchmark/SoSanh_SSMS.sql`: từng khối để chụp STATISTICS IO/TIME + execution plan trong SSMS.
- `benchmark/KiemTraDuLieu.sql`: chứng minh dữ liệu mẫu đúng ràng buộc.

## 5. Ứng dụng (phần của Kiệt)

- `app/db-nhom/03_app_optimized.sql`: báo cáo doanh thu, lấp đầy, hoa hồng đọc bảng tổng hợp; báo lỗi rõ nếu chưa cài `4..8`.
- `app/db-nhom/01_app_chung.sql`: `sp_HoiVien_LichSu` lấy danh sách gói trước rồi mới tìm check-in/lịch PT (trước đây quét cả LICHHEN_PT).
- `app/db-nhom/04_du_lieu_demo.sql`: chỉ tự điều chuyển HLV khi dữ liệu chưa có điều chuyển nào.
- Tài liệu app (`README.md`, `docs/KICH_BAN_DEMO.md`, `docs/HOP_DONG_STORED_PROCEDURE.md`) cập nhật theo dữ liệu mới. Test: 28/28 đạt.

## 6. Cài đặt một lệnh

`CaiDat_TatCa.bat` / `CaiDat_TatCa.py` ở thư mục gốc: tạo hai CSDL, nạp dữ liệu, cài thiết kế vật lý và procedure, ghi chuỗi kết nối cho app.
Không cần sqlcmd. Hướng dẫn: `docs/HUONG_DAN_CAI_DAT_WINDOWS.md`.

## 7. Quyết định đã chốt

- **Ngưỡng hạng** (20/12/2026): Silver dưới 10 triệu, Gold từ 10 đến dưới 30 triệu, Platinum từ 30 triệu, tính trên tổng chi tiêu 12 tháng.

## 8. Còn lại cho nhóm

1. **Báo cáo** (`docs/report_1.tex` mới có bìa + mục lục): phần mức vật lý có thể dùng `docs/THIET_KE_VAT_LY.md` làm khung, chèn ảnh chụp từ `SoSanh_SSMS.sql`.
2. **8–10 kịch bản sử dụng** cho báo cáo: kế hoạch giai đoạn 2 đã có danh sách 10 kịch bản; `app/docs/KICH_BAN_DEMO.md` là phiên bản chạy được trên app.
3. Nếu nhóm muốn phi chuẩn hóa (thêm `MaHV`, `NgayHetHan` vào `GOI_DANGKY`, `MaCN` vào `HOADON`), app vẫn chạy miễn giữ hợp đồng procedure.

## 9. Merge với bản repo 20/12/2026

- Bản 20/12 chỉ thêm `database/partition/` (partition `CHECKIN`), không file nào khác của nhóm bị sửa, nên không có xung đột dòng.
- Trùng ý tưởng: bản hoàn thiện cũng từng tự tạo partition `CHECKIN` (cùng cột, cùng RANGE RIGHT theo tháng, cùng clustered index).
  Khi merge **dùng partition của nhóm làm bản chính**; `4_Partition.sql` chỉ còn phần bổ sung và báo lỗi rõ nếu chưa chạy script của nhóm.
  Mọi file trong `database/partition/` giữ nguyên.
- `app/src/FitLifeHub.Web/appsettings.Development.json` bỏ khỏi repo và thêm vào `app/.gitignore`: bộ cài ghi chuỗi kết nối
  (có thể chứa mật khẩu SQL) vào file này, mỗi máy một khác.
- Đã cài lại từ đầu bằng `CaiDat_TatCa.py --tao-lai` trên bản merge, chạy `database/partition/2_VerifyDistribution.sql`, test app và đo lại.
