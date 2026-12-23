/*
    FitLife Hub - Giai doan 2
    File: AddConstraint.sql
    Muc dich: Them FK, UNIQUE, CHECK sau khi da tao tat ca bang.
    Dieu kien: Da chay CreateTable.sql thanh cong.
*/

USE [FitLifeHub_Original];
GO

 /* ========================================================
    1. FOREIGN KEY - NHOM 1
    ======================================================== */

ALTER TABLE dbo.CHINHANH_DICHVU
ADD CONSTRAINT FK_CHINHANH_DICHVU_CHINHANH
    FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH(MaCN);
GO
ALTER TABLE dbo.CHINHANH_DICHVU
ADD CONSTRAINT FK_CHINHANH_DICHVU_DICHVU
    FOREIGN KEY (MaDV) REFERENCES dbo.DICHVU(MaDV);
GO

ALTER TABLE dbo.GOIDICHVU
ADD CONSTRAINT FK_GOIDICHVU_DICHVU
    FOREIGN KEY (MaDV) REFERENCES dbo.DICHVU(MaDV);
GO

ALTER TABLE dbo.THIETBI
ADD CONSTRAINT FK_THIETBI_CHINHANH
    FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH(MaCN);
GO

/* =========================================================
   2. FOREIGN KEY - NHOM 2
   ========================================================= */

ALTER TABLE dbo.LICHSU_CONGTAC
ADD CONSTRAINT FK_LICHSU_CONGTAC_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO
ALTER TABLE dbo.LICHSU_CONGTAC
ADD CONSTRAINT FK_LICHSU_CONGTAC_CHINHANH
    FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH(MaCN);
GO

ALTER TABLE dbo.LICHSU_LUONG
ADD CONSTRAINT FK_LICHSU_LUONG_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO

/* =========================================================
   3. FOREIGN KEY - NHOM 3
   ========================================================= */

ALTER TABLE dbo.LOYALTY
ADD CONSTRAINT FK_LOYALTY_HOIVIEN
    FOREIGN KEY (MaHV) REFERENCES dbo.HOIVIEN(MaHV);
GO
ALTER TABLE dbo.LOYALTY
ADD CONSTRAINT FK_LOYALTY_HANG
    FOREIGN KEY (MaHang) REFERENCES dbo.HANG(MaHang);
GO

ALTER TABLE dbo.CHITIEU_KY
ADD CONSTRAINT FK_CHITIEU_KY_LOYALTY
    FOREIGN KEY (MaHV) REFERENCES dbo.LOYALTY(MaHV);
GO

ALTER TABLE dbo.LICHSU_HANG
ADD CONSTRAINT FK_LICHSU_HANG_LOYALTY
    FOREIGN KEY (MaHV) REFERENCES dbo.LOYALTY(MaHV);
GO
ALTER TABLE dbo.LICHSU_HANG
ADD CONSTRAINT FK_LICHSU_HANG_HANGCU
    FOREIGN KEY (HangCu) REFERENCES dbo.HANG(MaHang);
GO
ALTER TABLE dbo.LICHSU_HANG
ADD CONSTRAINT FK_LICHSU_HANG_HANGMOI
    FOREIGN KEY (HangMoi) REFERENCES dbo.HANG(MaHang);
GO

/* =========================================================
   4. FOREIGN KEY - NHOM 4
   ========================================================= */

ALTER TABLE dbo.HOADON
ADD CONSTRAINT FK_HOADON_HOIVIEN
    FOREIGN KEY (MaHV) REFERENCES dbo.HOIVIEN(MaHV);
GO
ALTER TABLE dbo.HOADON
ADD CONSTRAINT FK_HOADON_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO

ALTER TABLE dbo.THANHTOAN
ADD CONSTRAINT FK_THANHTOAN_HOADON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOADON(MaHD);
GO

ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT FK_CT_HOADON_HOADON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOADON(MaHD);
GO
ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT FK_CT_HOADON_GOIDICHVU
    FOREIGN KEY (MaGoi) REFERENCES dbo.GOIDICHVU(MaGoi);
GO
ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT FK_CT_HOADON_SANPHAM
    FOREIGN KEY (MaSP) REFERENCES dbo.SANPHAM(MaSP);
GO

ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT FK_HOANTIEN_HOADON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOADON(MaHD);
GO
ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT FK_HOANTIEN_NHANVIEN_THUCHIEN
    FOREIGN KEY (MaNVThucHien) REFERENCES dbo.NHANVIEN(MaNV);
GO
ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT FK_HOANTIEN_NHANVIEN_PHEDUYET
    FOREIGN KEY (MaNVPheDuyet) REFERENCES dbo.NHANVIEN(MaNV);
GO

ALTER TABLE dbo.CT_HOANTIEN
ADD CONSTRAINT FK_CT_HOANTIEN_HOANTIEN
    FOREIGN KEY (MaPhieuHoan) REFERENCES dbo.HOANTIEN(MaPhieuHoan);
GO

/* =========================================================
   5. FOREIGN KEY - NHOM 5
   ========================================================= */

ALTER TABLE dbo.GOI_DANGKY
ADD CONSTRAINT FK_GOI_DANGKY_CT_HOADON
    FOREIGN KEY (MaHD, STT) REFERENCES dbo.CT_HOADON(MaHD, STT);
GO

ALTER TABLE dbo.CHECKIN
ADD CONSTRAINT FK_CHECKIN_GOI_DANGKY
    FOREIGN KEY (MaDK) REFERENCES dbo.GOI_DANGKY(MaDK);
GO
ALTER TABLE dbo.CHECKIN
ADD CONSTRAINT FK_CHECKIN_THIETBI
    FOREIGN KEY (MaTB) REFERENCES dbo.THIETBI(MaTB);
GO

ALTER TABLE dbo.DIEUCHINH_CHECKIN
ADD CONSTRAINT FK_DIEUCHINH_CHECKIN_CHECKIN
    FOREIGN KEY (MaCheckIn) REFERENCES dbo.CHECKIN(MaCheckIn);
GO
ALTER TABLE dbo.DIEUCHINH_CHECKIN
ADD CONSTRAINT FK_DIEUCHINH_CHECKIN_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO

ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT FK_LICHHEN_PT_GOI_DANGKY
    FOREIGN KEY (MaDK) REFERENCES dbo.GOI_DANGKY(MaDK);
GO
ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT FK_LICHHEN_PT_CHINHANH
    FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH(MaCN);
GO
ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT FK_LICHHEN_PT_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO

ALTER TABLE dbo.TONKHO
ADD CONSTRAINT FK_TONKHO_CHINHANH
    FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH(MaCN);
GO
ALTER TABLE dbo.TONKHO
ADD CONSTRAINT FK_TONKHO_SANPHAM
    FOREIGN KEY (MaSP) REFERENCES dbo.SANPHAM(MaSP);
GO

ALTER TABLE dbo.NHATKY_TONKHO
ADD CONSTRAINT FK_NHATKY_TONKHO_TONKHO
    FOREIGN KEY (MaCN, MaSP) REFERENCES dbo.TONKHO(MaCN, MaSP);
GO
ALTER TABLE dbo.NHATKY_TONKHO
ADD CONSTRAINT FK_NHATKY_TONKHO_HOADON
    FOREIGN KEY (MaHD) REFERENCES dbo.HOADON(MaHD);
GO
ALTER TABLE dbo.NHATKY_TONKHO
ADD CONSTRAINT FK_NHATKY_TONKHO_NHANVIEN
    FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN(MaNV);
GO

/* =========================================================
   6. UNIQUE
   ========================================================= */

ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT UQ_HOIVIEN_CCCD UNIQUE (CCCD);
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT UQ_HOIVIEN_SDT UNIQUE (SDT);
GO

-- Email chi unique khi co gia tri; cho phep nhieu dong Email = NULL.
CREATE UNIQUE INDEX UX_HOIVIEN_Email_NotNull
ON dbo.HOIVIEN(Email)
WHERE Email IS NOT NULL;
GO

/* =========================================================
   7. CHECK - NHOM 1
   ========================================================= */

ALTER TABLE dbo.CHINHANH
ADD CONSTRAINT CK_CHINHANH_GioMoDong
    CHECK (GioMoCua < GioDongCua);
GO
ALTER TABLE dbo.CHINHANH
ADD CONSTRAINT CK_CHINHANH_SucChua
    CHECK (SucChua > 0);
GO
ALTER TABLE dbo.CHINHANH
ADD CONSTRAINT CK_CHINHANH_TenCN
    CHECK (LEN(LTRIM(RTRIM(TenCN))) > 0);
GO

ALTER TABLE dbo.GOIDICHVU
ADD CONSTRAINT CK_GOIDICHVU_ThoiHan
    CHECK (ThoiHan > 0);
GO
ALTER TABLE dbo.GOIDICHVU
ADD CONSTRAINT CK_GOIDICHVU_SoBuoiPT
    CHECK (SoBuoiPT >= 0);
GO
ALTER TABLE dbo.GOIDICHVU
ADD CONSTRAINT CK_GOIDICHVU_GiaTien
    CHECK (GiaTien > 0);
GO

ALTER TABLE dbo.SANPHAM
ADD CONSTRAINT CK_SANPHAM_GiaBan
    CHECK (GiaBan > 0);
GO

/* =========================================================
   8. CHECK - NHOM 2
   ========================================================= */

ALTER TABLE dbo.LICHSU_CONGTAC
ADD CONSTRAINT CK_LICHSU_CONGTAC_Ngay
    CHECK (DenNgay IS NULL OR DenNgay >= TuNgay);
GO

ALTER TABLE dbo.LICHSU_LUONG
ADD CONSTRAINT CK_LICHSU_LUONG_GiaTri
    CHECK (LuongCoBan >= 0 AND MucHoaHongBuoi >= 0);
GO

ALTER TABLE dbo.NHANVIEN
ADD CONSTRAINT CK_NHANVIEN_ChucVu
    CHECK (ChucVu IN (N'HLV', N'Lễ tân', N'Quản lý chi nhánh', N'Nhân viên bán hàng'));
GO

/* =========================================================
   9. CHECK - NHOM 3
   ========================================================= */

ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_CCCD_12So
    CHECK (CCCD NOT LIKE '%[^0-9]%' AND LEN(CCCD) = 12);
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_SDT_10So
    CHECK (SDT NOT LIKE '%[^0-9]%' AND LEN(SDT) = 10);
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_HoTen
    CHECK (LEN(LTRIM(RTRIM(HoTen))) > 0);
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_GioiTinh
    CHECK (GioiTinh IN (N'Nam', N'Nữ', N'Khác'));
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_NgaySinh
    CHECK (NgaySinh < NgayDangKy);
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_TrangThai
    CHECK (TrangThai IN (N'Đang hoạt động', N'Tạm khóa', N'Ngừng hoạt động'));
GO
ALTER TABLE dbo.HOIVIEN
ADD CONSTRAINT CK_HOIVIEN_Email
    CHECK (Email IS NULL OR Email LIKE '%_@_%._%');
GO

ALTER TABLE dbo.HANG
ADD CONSTRAINT CK_HANG_Nguong
    CHECK (NguongDuoi >= 0 AND NguongTren >= NguongDuoi);
GO

ALTER TABLE dbo.LOYALTY
ADD CONSTRAINT CK_LOYALTY_GiaTri
    CHECK (DiemThuong >= 0 AND TongChiTieu12T >= 0);
GO

ALTER TABLE dbo.CHITIEU_KY
ADD CONSTRAINT CK_CHITIEU_KY_SoTien
    CHECK (SoTien >= 0);
GO

ALTER TABLE dbo.GOI_DANGKY ADD CONSTRAINT CK_GOI_DANGKY_TrangThai
    CHECK (TrangThai IN (N'Đang hoạt động', N'Tạm ngưng', N'Hết hạn', N'Đã hủy'));
GO
ALTER TABLE dbo.LICHHEN_PT ADD CONSTRAINT CK_LICHHEN_PT_TrangThai
    CHECK (TrangThai IN (N'Đã đặt', N'Đã hoàn thành', N'Đã hủy'));
GO

/* =========================================================
   10. CHECK - NHOM 4
   ========================================================= */

ALTER TABLE dbo.HOADON
ADD CONSTRAINT CK_HOADON_GiamGia
    CHECK (GiamGia >= 0);
GO
ALTER TABLE dbo.HOADON
ADD CONSTRAINT CK_HOADON_TongTien
    CHECK (TongTien >= 0);
GO
-- Trang thai hoa don hien duoc gioi han o 5 gia tri ben duoi.
-- Neu nghiep vu bo sung trang thai, cap nhat CHECK tuong ung.
ALTER TABLE dbo.HOADON
ADD CONSTRAINT CK_HOADON_TrangThai
    CHECK (TrangThai IN (N'Chờ thanh toán', N'Đã thanh toán', N'Đã hủy', N'Hoàn một phần', N'Hoàn toàn bộ'));
GO

ALTER TABLE dbo.THANHTOAN
ADD CONSTRAINT CK_THANHTOAN_SoTien
    CHECK (SoTien > 0);
GO
ALTER TABLE dbo.THANHTOAN
ADD CONSTRAINT CK_THANHTOAN_HinhThuc
    CHECK (HinhThuc IN (N'Tiền mặt', N'VNPay', N'Thẻ'));
GO
ALTER TABLE dbo.THANHTOAN
ADD CONSTRAINT CK_THANHTOAN_KetQua
    CHECK (KetQua IN (N'Thành công', N'Thất bại'));
GO

ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT CK_CT_HOADON_SoLuong
    CHECK (SoLuong > 0);
GO
ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT CK_CT_HOADON_DonGia
    CHECK (DonGia > 0);
GO
ALTER TABLE dbo.CT_HOADON
ADD CONSTRAINT CK_CT_HOADON_LoaiDong
    CHECK (
        (MaGoi IS NOT NULL AND MaSP IS NULL)
        OR
        (MaGoi IS NULL AND MaSP IS NOT NULL)
    );
GO

ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT CK_HOANTIEN_SoTien
    CHECK (SoTienHoan > 0);
GO
ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT CK_HOANTIEN_TrangThai
    CHECK (TrangThaiDuyet IN (N'Chờ duyệt', N'Đã duyệt', N'Từ chối'));
GO
ALTER TABLE dbo.HOANTIEN
ADD CONSTRAINT CK_HOANTIEN_ThoiDiemDuyet
    CHECK (
        (TrangThaiDuyet = N'Chờ duyệt' AND ThoiDiemDuyet IS NULL AND MaNVPheDuyet IS NULL)
        OR
        (TrangThaiDuyet IN (N'Đã duyệt', N'Từ chối')
         AND ThoiDiemDuyet IS NOT NULL AND MaNVPheDuyet IS NOT NULL)
    );
GO

ALTER TABLE dbo.CT_HOANTIEN
ADD CONSTRAINT CK_CT_HOANTIEN_SoLuong
    CHECK (SoLuongHoan > 0);
GO
ALTER TABLE dbo.CT_HOANTIEN
ADD CONSTRAINT CK_CT_HOANTIEN_SoTien
    CHECK (SoTienHoan > 0);
GO

/* =========================================================
   11. CHECK - NHOM 5
   ========================================================= */

ALTER TABLE dbo.GOI_DANGKY
ADD CONSTRAINT CK_GOI_DANGKY_SoBuoi
    CHECK (SoBuoiPT >= 0 AND SoBuoiConLai >= 0 AND SoBuoiConLai <= SoBuoiPT);
GO

ALTER TABLE dbo.CHECKIN
ADD CONSTRAINT CK_CHECKIN_ThoiGian
    CHECK (TGRa IS NULL OR TGRa >= TGVao);
GO

ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT CK_LICHHEN_PT_ThoiGian
    CHECK (TGKetThuc > TGBatDau);
GO
ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT CK_LICHHEN_PT_DiemDanhGia
    CHECK (DiemDanhGia IS NULL OR DiemDanhGia BETWEEN 1 AND 5);
GO
ALTER TABLE dbo.LICHHEN_PT
ADD CONSTRAINT CK_LICHHEN_PT_ThongTinHuy
    CHECK (
        (TrangThai = N'Đã hủy' AND LyDoHuy IS NOT NULL AND TGHuy IS NOT NULL)
        OR
        (TrangThai <> N'Đã hủy' AND LyDoHuy IS NULL AND TGHuy IS NULL)
    );
GO

ALTER TABLE dbo.TONKHO
ADD CONSTRAINT CK_TONKHO_SoLuong
    CHECK (SoLuongTon >= 0 AND NguongToiThieu >= 0);
GO

ALTER TABLE dbo.NHATKY_TONKHO
ADD CONSTRAINT CK_NHATKY_TONKHO_DauSL
    CHECK (
        (LoaiThayDoi = N'Bán' AND SLThayDoi < 0)
        OR (LoaiThayDoi IN (N'Nhập', N'Hoàn trả') AND SLThayDoi > 0)
        OR (LoaiThayDoi IN (N'Điều chỉnh', N'Kiểm kê') AND SLThayDoi <> 0)
    );
GO

ALTER TABLE dbo.NHATKY_TONKHO
ADD CONSTRAINT CK_NHATKY_TONKHO_LoaiThayDoi
    CHECK (LoaiThayDoi IN (N'Bán', N'Nhập', N'Điều chỉnh', N'Kiểm kê', N'Hoàn trả'));
GO

/*
    CAC RANG BUOC NGHIEP VU CAN XU LY BANG TRIGGER / STORED PROCEDURE:

    1. GOI_DANGKY:
       - NgayBatDau va thoi han goi de xac dinh ngay het han (schema hien tai
         khong co cot NgayHetHan).
       - Khong chong lan voi goi dang ky cung dich vu cua cung hoi vien.
       - Muon kiem tra dung can truy van HOIVIEN/GOI_DANGKY/CT_HOADON/
         GOIDICHVU; CHECK constraint khong the tu JOIN bang khac.

    2. LICHSU_CONGTAC:
       - Neu nghiep vu chi cho phep mot lich su cong tac dang mo cho moi NV,
         can trigger/procedure hoac filtered unique index (neu quy tac duoc chot).

    3. CT_HOANTIEN:
       - CT_HOANTIEN lien ket voi HOANTIEN qua MaPhieuHoan; MaHD nam o bang
         HOANTIEN. Trigger Giai doan 1 kiem tra dong hoa don tuong ung bang cap
         (HOANTIEN.MaHD, CT_HOANTIEN.STT) trong CT_HOADON.
       - Khong the khai bao FK truc tiep cho cap nay khi MaHD khong nam trong
         CT_HOANTIEN; khong can them MaHD neu trigger tiep tuc duoc su dung.

    4. Cac rang buoc tinh TongTien, SoTienHoan, cap nhat ton kho, diem thuong,
       hang thanh vien va SoBuoiConLai can duoc dam bao bang Stored Procedure/
       Trigger va transaction, khong chi bang CHECK.
*/
