# Hợp đồng stored procedure giữa ứng dụng và CSDL

Ứng dụng chỉ gọi các procedure dưới đây (schema `dbo`). Bản cài đặt hiện tại nằm trong `db-nhom/` và chạy trên đúng
25 bảng của nhóm (`FitLifeHub_Original`, `FitLifeHub`). Thành viên làm thiết kế vật lý có thể đổi cách cài đặt bên trong
(index, phi chuẩn hóa, partition, trigger) thoải mái, miễn là giữ đúng:

1. Tên procedure và tên tham số (Dapper truyền theo tên, thứ tự không quan trọng).
2. Tên cột của result set (Dapper map theo tên cột, cột thừa được bỏ qua, cột thiếu sẽ ra giá trị rỗng).
3. Lỗi nghiệp vụ dùng `THROW 50xxx, N'thông báo', 1;` (số ≥ 50000). App hiển thị nguyên văn thông báo.

Kiểu bảng dùng chung:

```sql
CREATE TYPE dbo.tt_ChiTietHoaDon AS TABLE (MaGoi VARCHAR(20) NULL, MaSP VARCHAR(20) NULL, SoLuong INT NOT NULL);
```

## Cách procedure suy ra dữ liệu lược đồ nhóm không lưu sẵn

| Cần | Suy ra từ |
|---|---|
| Hội viên của gói / check-in / lịch PT | `GOI_DANGKY.MaHD -> HOADON.MaHV` |
| Ngày hết hạn gói | `DATEADD(DAY, GOIDICHVU.ThoiHan, GOI_DANGKY.NgayBatDau)` (ThoiHan tính bằng ngày) |
| Dịch vụ của gói | `GOI_DANGKY(MaHD, STT) -> CT_HOADON.MaGoi -> GOIDICHVU.MaDV` |
| Chi nhánh của hóa đơn | `LICHSU_CONGTAC` của nhân viên lập tại ngày lập |
| Chi nhánh của lượt check-in | `CHECKIN.MaTB -> THIETBI.MaCN` |
| HLV | `NHANVIEN.ChucVu` thuộc (`HLV`, `Huấn luyện viên`, `Huan luyen vien`, `PT`), xem view `vw_App_HLV` |
| Gói có buổi PT | `GOI_DANGKY.SoBuoiPT > 0` |

Trạng thái dùng đúng giá trị CHECK của nhóm: gói `Đang hoạt động`, lịch PT `Đã đặt / Đã hoàn thành / Đã hủy`.
Mã do ứng dụng sinh có tiền tố riêng (`HV`, `HD`, `DK`, `CI`, `LH`, `TT`, `NK` + số từ sequence `seq_App_*`), không trùng mã `GEN-`/`TEST-`.
Lượt check-in "đang mở" chỉ tính trong ngày (lượt quên check-out từ hôm trước không chặn hội viên).

## 1. Danh mục (chỉ đọc)

| Procedure | Tham số | Cột trả về |
|---|---|---|
| `sp_DanhMuc_ChiNhanh` | – | MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua |
| `sp_DanhMuc_ThietBi` | @MaCN = NULL | MaTB, LoaiTB, ViTri, TrangThai, MaCN, TenCN |
| `sp_DanhMuc_HLV` | @MaCN, @Ngay = NULL | MaNV, HoTen, SDT (HLV công tác tại chi nhánh vào ngày đó) |
| `sp_DanhMuc_NhanVienLapHD` | @MaCN | MaNV, HoTen, ChucVu |
| `sp_DanhMuc_NhanVien` | @ChucVu = NULL | MaNV, HoTen, SDT, ChucVu, MaCN, TenCN |
| `sp_DanhMuc_GoiDichVu` | – | MaGoi, TenGoi, ThoiHan, SoBuoiPT, GiaTien, NhomDV |
| `sp_DanhMuc_SanPham` | @MaCN | MaSP, TenSP, LoaiSP, GiaBan, SoLuongTon |

## 2. Hội viên

| Procedure | Tham số | Kết quả | Lỗi |
|---|---|---|---|
| `sp_HoiVien_TimKiem` | @TuKhoa = NULL, @Top = 50 | MaHV, HoTen, SDT, CCCD, Email, GioiTinh, NgaySinh, NgayDangKy, TrangThai, TenHang, DiemThuong | – |
| `sp_HoiVien_ChiTiet` | @MaHV | RS1: thông tin + DiemThuong, TongChiTieu12T, TenHang. RS2: gói còn hạn (MaDK, TenGoi, NhomDV, NgayBatDau, NgayHetHan, SoBuoiPT, SoBuoiConLai, TrangThai) | 50001 |
| `sp_HoiVien_Them` | @HoTen, @CCCD, @SDT, @Email = NULL, @GioiTinh, @NgaySinh | MaHV | 50011–50019 |
| `sp_HoiVien_CapNhat` | @MaHV, @HoTen, @SDT, @Email, @GioiTinh, @NgaySinh, @TrangThai | MaHV | 50001, 50011–50020 |
| `sp_HoiVien_LichSu` | @MaHV, @TuNgay = NULL, @DenNgay = NULL | RS1: check-in (MaCheckIn, TGVao, TGRa, TuDongDong, MaCN, TenCN, MaTB, MaDK). RS2: lịch PT (MaLH, TGBatDau, TGKetThuc, TrangThai, DiemDanhGia, LyDoHuy, MaNV, HLV, MaCN, TenCN, MaDK) | 50002 |

## 3. Check-in (bản Opt và Base cùng chữ ký)

| Procedure | Tham số | Kết quả | Lỗi |
|---|---|---|---|
| `sp_CheckIn` | @MaHV, @MaTB, @ThoiDiem = NULL | MaCheckIn, TGVao, MaCN, TenCN, MaDK, GoiDung, NgayHetHan | 50101–50106 |
| `sp_CheckOut` | @MaHV, @ThoiDiem = NULL | MaCheckIn, TGVao, TGRa, SoPhut | 50111, 50112 |

## 4. Lịch PT

| Procedure | Tham số | Kết quả | Lỗi |
|---|---|---|---|
| `sp_LichPT_GoiConBuoi` | @MaHV | MaDK, TenGoi, NgayBatDau, NgayHetHan, SoBuoiPT, SoBuoiConLai, CNMua | – |
| `sp_LichPT_LichHLV` | @MaNV, @Ngay | MaLH, TGBatDau, TGKetThuc, TrangThai, MaHV, HoiVien, MaCN | – |
| `sp_DatLichPT` | @MaDK, @MaNV, @MaCN, @TGBatDau, @SoPhut = 60, @DelayMs = 0 | MaLH, SoBuoiConLai | 50201–50207 |
| `sp_HuyLichPT` | @MaLH (VARCHAR), @LyDo | MaLH, HoanBuoi (bit: 1 nếu hủy trước ≥ 240 phút) | 50210–50212 |
| `sp_HoanThanhLichPT` | @MaLH (VARCHAR) | MaLH, TrangThai | 50211, 50213, 50214 |
| `sp_DanhGiaLichPT` | @MaLH (VARCHAR), @Diem | MaLH, DiemDanhGia | 50211, 50215–50217 |

`@DelayMs` chỉ dùng cho trang demo: chèn `WAITFOR DELAY` giữa bước kiểm tra và bước ghi để lộ rõ race condition ở bản Base.
Bản chính thức có thể giữ tham số này nhưng bỏ qua giá trị.

## 5. Hóa đơn

| Procedure | Tham số | Kết quả | Lỗi |
|---|---|---|---|
| `sp_HoaDon_Tao` | @MaNV, @MaHV = NULL, @GiamGia = 0, @ChiTiet `tt_ChiTietHoaDon` | MaHD, MaCN, TamTinh, GiamGia, TongTien | 50301, 50303–50309 |
| `sp_HoaDon_ChiTiet` | @MaHD | RS1: MaHD, NgayLap, GiamGia, TongTien, TrangThai, MaHV, HoiVien, MaNV, NhanVien, MaCN, TenCN. RS2: STT, MaGoi, MaSP, Ten, SoLuong, DonGia, ThanhTien | 50310 |
| `sp_ThanhToanHoaDon` | @MaHD, @HinhThuc (Tiền mặt / VNPay / Thẻ), @MaGiaoDich = NULL | MaHD, TongTien, DiemCong, DiemThuong, TongChiTieu12T, HangCu, HangMoi | 50302, 50303, 50310–50312 |

## 6. Báo cáo

| Procedure | Tham số | Cột trả về | Lỗi |
|---|---|---|---|
| `sp_BaoCao_DoanhThu` | @MaCN = NULL, @TuNgay, @DenNgay, @KieuNhom = 'THANG' (NGAY/THANG/QUY/NAM) | Ky, MaCN, TenCN, SoHoaDon, DoanhThu | 50402, 50403 |
| `sp_BaoCao_LapDayTheoGio` | @MaCN, @Ngay | Gio, số người có mặt, tỷ lệ so với SucChua | 50401 |
| `sp_BaoCao_PhanBoHang` | – | số hội viên theo hạng | – |
| `sp_BaoCao_GoiDoanhThuCao` | @SoThang = 6, @Top = 10 | gói và doanh thu | – |
| `sp_BaoCao_TonKho` | @MaCN | tồn kho sản phẩm | – |
| `sp_BaoCao_HoiVienSapHetHan` | @MaCN, @SoNgay = 14 | hội viên có gói sắp hết hạn | – |

Tên cột chính xác của các báo cáo xem trong `db-nhom/01_app_chung.sql` và `src/FitLifeHub.Web/Models/Dtos.cs`.

## 7. Nhân sự

| Procedure | Tham số | Kết quả | Lỗi |
|---|---|---|---|
| `sp_NhanSu_DieuChuyen` | @MaNV, @MaCNMoi, @NgayHieuLuc | xác nhận điều chuyển | 50501–50504 |
| `sp_NhanSu_LichSuCongTac` | @MaNV | các bản ghi LICHSU_CONGTAC | – |
| `sp_TinhHoaHong` | @Nam, @Thang, @MaCN = NULL | MaNV, HoTen, MaCN, TenCN, SoBuoi, HoaHong (mỗi HLV một dòng cho mỗi chi nhánh đã dạy trong tháng) | 50505 |

## 8. Hỗ trợ trang demo (chỉ dùng cho buổi trình bày)

| Procedure | Mục đích |
|---|---|
| `sp_Demo_HoiVienMau` @Top | Lấy hội viên có gói Gym còn hạn, không có lượt check-in đang mở |
| `sp_Demo_ChuanBiDatLich` @SoYeuCau | RS1: một khung giờ trống ngày mai (MaNV, MaCN, TGBatDau, TGKetThuc). RS2: các gói PT của các hội viên khác nhau |
| `sp_Demo_DonDepDatLich` @MaNV, @TGBatDau | Xóa lịch demo vừa tạo và hoàn buổi (50602 nếu không phải tương lai) |

## Bảng mã lỗi

| Mã | Thông báo |
|---|---|
| 50001 | Không tìm thấy hội viên. |
| 50002 | Từ ngày phải nhỏ hơn hoặc bằng đến ngày. |
| 50011–50016 | Kiểm tra họ tên, CCCD 12 số, SĐT 10 số, email, giới tính, ngày sinh |
| 50017 / 50018 / 50019 | CCCD / SĐT / Email đã được đăng ký cho hội viên khác. |
| 50020 | Trạng thái không hợp lệ. |
| 50101 | Mã hội viên không tồn tại. |
| 50102 | Hội viên đang bị khóa hoặc ngừng hoạt động. |
| 50103 | Thiết bị kiểm soát không hợp lệ hoặc đang bảo trì. |
| 50104 | Ngoài giờ mở cửa của chi nhánh. |
| 50105 | Không có gói tập còn hiệu lực dùng được tại chi nhánh này. |
| 50106 | Hội viên còn lượt check-in chưa check-out. |
| 50111 / 50112 | Không có lượt check-in đang mở / Thời gian ra phải sau thời gian vào. |
| 50201 / 50202 | Gói PT không tồn tại hoặc hết hạn / đã hết buổi. |
| 50203 | Chi nhánh không có PT 1-1, hoặc HLV không thuộc chi nhánh vào ngày tập. |
| 50204 | Thời điểm không hợp lệ (quá khứ, ngoài giờ mở cửa, thời lượng ngoài 30–180 phút). |
| 50205 | Khung giờ này HLV đã có người đặt. |
| 50206 | Hội viên đã có lịch khác trùng khung giờ này. |
| 50207 | Hệ thống đang bận, vui lòng thử lại (không lấy được khóa). |
| 50210–50217 | Hủy/hoàn thành/đánh giá lịch PT không hợp lệ |
| 50301–50312 | Lập hóa đơn và thanh toán không hợp lệ (nhân viên, mã giao dịch, tồn kho, dòng hóa đơn, giảm giá, trạng thái) |
| 50401–50403 | Tham số báo cáo không hợp lệ |
| 50501–50505 | Điều chuyển nhân sự / tháng năm không hợp lệ |
| 50506 | Các giai đoạn công tác của nhân viên bị chồng lấn (trigger `trg_LICHSU_CONGTAC_KhongChongLan`, chỉ FitLifeHub) |
| 50601–50602, 50690 | Lỗi của procedure/script hỗ trợ demo (50690 cũng báo chưa cài `database_optimized/4..8` trước `03_app_optimized.sql`) |

Danh sách đầy đủ từng thông báo: `grep -h "THROW 50" db-nhom/*.sql`.
