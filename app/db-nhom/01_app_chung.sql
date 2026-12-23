/* =====================================================================
   FitLife Hub - Stored procedure của ỨNG DỤNG, viết trên đúng 25 bảng của nhóm
   (database_original/1_CreateTables.sql + 2_AddConstraints.sql).
   Chạy trên CẢ HAI CSDL: FitLifeHub_Original và FitLifeHub. Không sửa bảng nào.

   Những gì lược đồ nhóm không lưu sẵn được suy ra như sau:
   - Hội viên của gói/check-in/lịch PT : GOI_DANGKY -> HOADON.MaHV
   - Ngày hết hạn gói                  : DATEADD(MONTH, GOIDICHVU.ThoiHan, GOI_DANGKY.NgayBatDau)   -- ThoiHan tính bằng THÁNG (3/6/12, RB2 giai đoạn 1)
   - Dịch vụ của gói                   : GOI_DANGKY -> CT_HOADON(MaHD, STT) -> GOIDICHVU.MaDV
   - Chi nhánh của hóa đơn             : LICHSU_CONGTAC của nhân viên lập tại ngày lập
   - Chi nhánh của lượt check-in       : THIETBI.MaCN

   Lỗi nghiệp vụ: THROW 50xxx kèm thông báo tiếng Việt (ứng dụng hiển thị nguyên văn).
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- Kiểu bảng và sequence sinh mã ---------- */
IF TYPE_ID(N'dbo.tt_ChiTietHoaDon') IS NULL
    CREATE TYPE dbo.tt_ChiTietHoaDon AS TABLE (MaGoi VARCHAR(20) NULL, MaSP VARCHAR(20) NULL, SoLuong INT NOT NULL);
GO
-- Mã do ứng dụng sinh có tiền tố riêng, không trùng mã GEN-/TEST- của script dữ liệu
IF OBJECT_ID(N'dbo.seq_App_HoiVien') IS NULL CREATE SEQUENCE dbo.seq_App_HoiVien AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_HoaDon')  IS NULL CREATE SEQUENCE dbo.seq_App_HoaDon  AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_DangKy')  IS NULL CREATE SEQUENCE dbo.seq_App_DangKy  AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_CheckIn') IS NULL CREATE SEQUENCE dbo.seq_App_CheckIn AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_LichHen') IS NULL CREATE SEQUENCE dbo.seq_App_LichHen AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_ThanhToan') IS NULL CREATE SEQUENCE dbo.seq_App_ThanhToan AS BIGINT START WITH 1;
IF OBJECT_ID(N'dbo.seq_App_NhatKy')  IS NULL CREATE SEQUENCE dbo.seq_App_NhatKy  AS BIGINT START WITH 1;
GO

/* ---------- View dùng chung ---------- */
-- Gói đã đăng ký kèm các thông tin suy ra (hội viên, dịch vụ, ngày hết hạn)
CREATE OR ALTER VIEW dbo.vw_App_GoiDangKy AS
SELECT g.MaDK, hd.MaHV, gd.MaDV, gd.MaGoi, gd.TenGoi, g.NgayBatDau,
       NgayHetHan = DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau),   -- ThoiHan: số THÁNG
       g.SoBuoiPT, g.SoBuoiConLai, g.TrangThai, g.MaHD, g.STT, hd.MaNV, hd.NgayLap
FROM dbo.GOI_DANGKY g
JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
JOIN dbo.HOADON hd ON hd.MaHD = g.MaHD;
GO
-- Nhân viên là huấn luyện viên (chấp nhận các cách ghi chức vụ đang có trong dữ liệu)
CREATE OR ALTER VIEW dbo.vw_App_HLV AS
SELECT MaNV, HoTen, SDT FROM dbo.NHANVIEN
WHERE ChucVu IN (N'HLV', N'Huấn luyện viên', N'Huan luyen vien', N'PT');
GO

/* ============================ DANH MỤC ============================ */
CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_ChiNhanh AS
BEGIN
    SET NOCOUNT ON;
    SELECT MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua FROM dbo.CHINHANH ORDER BY MaCN;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_ThietBi @MaCN VARCHAR(20) = NULL AS
BEGIN
    SET NOCOUNT ON;
    SELECT tb.MaTB, tb.LoaiTB, tb.ViTri, tb.TrangThai, tb.MaCN, cn.TenCN
    FROM dbo.THIETBI tb JOIN dbo.CHINHANH cn ON cn.MaCN = tb.MaCN
    WHERE @MaCN IS NULL OR tb.MaCN = @MaCN
    ORDER BY tb.MaCN, tb.MaTB;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_HLV @MaCN VARCHAR(20), @Ngay DATE = NULL AS
BEGIN
    SET NOCOUNT ON;
    SET @Ngay = ISNULL(@Ngay, CAST(SYSDATETIME() AS DATE));
    SELECT h.MaNV, h.HoTen, h.SDT
    FROM dbo.vw_App_HLV h JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = h.MaNV
    WHERE ls.MaCN = @MaCN AND ls.TuNgay <= @Ngay AND (ls.DenNgay IS NULL OR @Ngay < ls.DenNgay)
    ORDER BY h.HoTen;
END
GO

-- Nhân viên (không phải HLV) đang công tác tại chi nhánh: được lập hóa đơn
CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_NhanVienLapHD @MaCN VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    SELECT nv.MaNV, nv.HoTen, nv.ChucVu
    FROM dbo.NHANVIEN nv JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL
    WHERE ls.MaCN = @MaCN AND NOT EXISTS (SELECT 1 FROM dbo.vw_App_HLV h WHERE h.MaNV = nv.MaNV)
    ORDER BY nv.ChucVu, nv.HoTen;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_NhanVien @ChucVu NVARCHAR(50) = NULL AS
BEGIN
    SET NOCOUNT ON;
    SELECT nv.MaNV, nv.HoTen, nv.SDT, nv.ChucVu, ls.MaCN, cn.TenCN
    FROM dbo.NHANVIEN nv
    LEFT JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL
    LEFT JOIN dbo.CHINHANH cn ON cn.MaCN = ls.MaCN
    WHERE @ChucVu IS NULL OR nv.ChucVu = @ChucVu
    ORDER BY nv.MaNV;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_GoiDichVu AS
BEGIN
    SET NOCOUNT ON;
    SELECT g.MaGoi, g.TenGoi, g.ThoiHan, g.SoBuoiPT, g.GiaTien, dv.NhomDV
    FROM dbo.GOIDICHVU g JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
    WHERE g.TrangThai IN (N'Đang bán', N'Dang ban')
    ORDER BY dv.NhomDV, g.GiaTien;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhMuc_SanPham @MaCN VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    SELECT sp.MaSP, sp.TenSP, sp.LoaiSP, sp.GiaBan, SoLuongTon = ISNULL(tk.SoLuongTon, 0)
    FROM dbo.SANPHAM sp LEFT JOIN dbo.TONKHO tk ON tk.MaSP = sp.MaSP AND tk.MaCN = @MaCN
    ORDER BY sp.LoaiSP, sp.TenSP;
END
GO

/* ============================ HỘI VIÊN ============================ */
CREATE OR ALTER PROCEDURE dbo.sp_HoiVien_TimKiem @TuKhoa NVARCHAR(100) = NULL, @Top INT = 50 AS
BEGIN
    SET NOCOUNT ON;
    SET @TuKhoa = LTRIM(RTRIM(ISNULL(@TuKhoa, N'')));
    IF @Top IS NULL OR @Top < 1 OR @Top > 500 SET @Top = 50;

    SELECT TOP (@Top) hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.Email, hv.GioiTinh, hv.NgaySinh,
           hv.NgayDangKy, hv.TrangThai, TenHang = h.TenHang, DiemThuong = l.DiemThuong
    FROM dbo.HOIVIEN hv
    LEFT JOIN dbo.LOYALTY l ON l.MaHV = hv.MaHV
    LEFT JOIN dbo.HANG h ON h.MaHang = l.MaHang
    WHERE @TuKhoa = N''
       OR hv.MaHV = @TuKhoa
       OR (@TuKhoa NOT LIKE N'%[^0-9]%' AND (hv.SDT LIKE @TuKhoa + '%' OR hv.CCCD = @TuKhoa))
       OR (@TuKhoa LIKE N'%[^0-9]%' AND hv.HoTen LIKE N'%' + @TuKhoa + N'%')
    ORDER BY hv.NgayDangKy DESC, hv.MaHV DESC
    OPTION (RECOMPILE);
END
GO

-- RS1: thông tin + điểm/hạng; RS2: các gói còn hiệu lực
CREATE OR ALTER PROCEDURE dbo.sp_HoiVien_ChiTiet @MaHV VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE MaHV = @MaHV)
        THROW 50001, N'Không tìm thấy hội viên.', 1;

    SELECT hv.MaHV, hv.HoTen, hv.SDT, hv.CCCD, hv.Email, hv.GioiTinh, hv.NgaySinh, hv.NgayDangKy, hv.TrangThai,
           l.DiemThuong, l.TongChiTieu12T, h.TenHang
    FROM dbo.HOIVIEN hv LEFT JOIN dbo.LOYALTY l ON l.MaHV = hv.MaHV LEFT JOIN dbo.HANG h ON h.MaHang = l.MaHang
    WHERE hv.MaHV = @MaHV;

    SELECT g.MaDK, g.TenGoi, dv.NhomDV, g.NgayBatDau, g.NgayHetHan, g.SoBuoiPT, g.SoBuoiConLai, g.TrangThai
    FROM dbo.vw_App_GoiDangKy g JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
    WHERE g.MaHV = @MaHV AND g.TrangThai = N'Đang hoạt động' AND g.NgayHetHan > CAST(SYSDATETIME() AS DATE)
    ORDER BY g.NgayHetHan;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp__HoiVien_KiemTra
    @MaHV VARCHAR(20), @HoTen NVARCHAR(100), @CCCD CHAR(12), @SDT VARCHAR(15), @Email VARCHAR(100),
    @GioiTinh NVARCHAR(10), @NgaySinh DATE
AS
BEGIN
    SET NOCOUNT ON;
    IF LEN(LTRIM(RTRIM(ISNULL(@HoTen, N'')))) = 0 THROW 50011, N'Họ tên không được để trống.', 1;
    IF @CCCD IS NULL OR LEN(@CCCD) <> 12 OR @CCCD LIKE '%[^0-9]%' THROW 50012, N'CCCD phải gồm đúng 12 chữ số.', 1;
    IF @SDT IS NULL OR LEN(@SDT) <> 10 OR @SDT LIKE '%[^0-9]%' THROW 50013, N'Số điện thoại phải gồm đúng 10 chữ số.', 1;
    IF @Email IS NOT NULL AND @Email NOT LIKE '%_@_%._%' THROW 50014, N'Email không đúng định dạng.', 1;
    IF @GioiTinh NOT IN (N'Nam', N'Nữ', N'Khác') THROW 50015, N'Giới tính chỉ nhận Nam, Nữ hoặc Khác.', 1;
    IF @NgaySinh IS NULL OR @NgaySinh >= CAST(SYSDATETIME() AS DATE) THROW 50016, N'Ngày sinh phải trước ngày đăng ký.', 1;
    IF EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE CCCD = @CCCD AND (@MaHV IS NULL OR MaHV <> @MaHV))
        THROW 50017, N'CCCD đã được đăng ký cho hội viên khác.', 1;
    IF EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE SDT = @SDT AND (@MaHV IS NULL OR MaHV <> @MaHV))
        THROW 50018, N'Số điện thoại đã được đăng ký cho hội viên khác.', 1;
    IF @Email IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE Email = @Email AND (@MaHV IS NULL OR MaHV <> @MaHV))
        THROW 50019, N'Email đã được đăng ký cho hội viên khác.', 1;
END
GO

-- RS: MaHV mới
CREATE OR ALTER PROCEDURE dbo.sp_HoiVien_Them
    @HoTen NVARCHAR(100), @CCCD CHAR(12), @SDT VARCHAR(15), @Email VARCHAR(100) = NULL,
    @GioiTinh NVARCHAR(10), @NgaySinh DATE
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @Email = NULLIF(LTRIM(RTRIM(@Email)), '');
    EXEC dbo.sp__HoiVien_KiemTra NULL, @HoTen, @CCCD, @SDT, @Email, @GioiTinh, @NgaySinh;

    DECLARE @MaHV VARCHAR(15) = 'HV' + RIGHT('00000000' + CAST(NEXT VALUE FOR dbo.seq_App_HoiVien AS VARCHAR(18)), 8);
    BEGIN TRAN;
        INSERT dbo.HOIVIEN(MaHV, HoTen, CCCD, SDT, Email, GioiTinh, NgaySinh, NgayDangKy, TrangThai)
        VALUES (@MaHV, LTRIM(RTRIM(@HoTen)), @CCCD, @SDT, @Email, @GioiTinh, @NgaySinh, CAST(SYSDATETIME() AS DATE), N'Đang hoạt động');
        INSERT dbo.LOYALTY(MaHV, DiemThuong, TongChiTieu12T, NgayCapNhat, MaHang)
        VALUES (@MaHV, 0, 0, SYSDATETIME(), NULL);
    COMMIT;
    SELECT MaHV = @MaHV;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_HoiVien_CapNhat
    @MaHV VARCHAR(20), @HoTen NVARCHAR(100), @SDT VARCHAR(15), @Email VARCHAR(100) = NULL,
    @GioiTinh NVARCHAR(10), @NgaySinh DATE, @TrangThai NVARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @CCCD CHAR(12) = (SELECT CCCD FROM dbo.HOIVIEN WHERE MaHV = @MaHV);
    IF @CCCD IS NULL THROW 50001, N'Không tìm thấy hội viên.', 1;
    IF @TrangThai NOT IN (N'Đang hoạt động', N'Tạm khóa', N'Ngừng hoạt động')
        THROW 50020, N'Trạng thái không hợp lệ.', 1;
    SET @Email = NULLIF(LTRIM(RTRIM(@Email)), '');
    EXEC dbo.sp__HoiVien_KiemTra @MaHV, @HoTen, @CCCD, @SDT, @Email, @GioiTinh, @NgaySinh;
    IF @NgaySinh >= (SELECT NgayDangKy FROM dbo.HOIVIEN WHERE MaHV = @MaHV)
        THROW 50016, N'Ngày sinh phải trước ngày đăng ký.', 1;

    UPDATE dbo.HOIVIEN SET HoTen = LTRIM(RTRIM(@HoTen)), SDT = @SDT, Email = @Email, GioiTinh = @GioiTinh,
                           NgaySinh = @NgaySinh, TrangThai = @TrangThai
    WHERE MaHV = @MaHV;
    SELECT SoDongCapNhat = @@ROWCOUNT;
END
GO

-- RS1: lịch sử check-in; RS2: lịch PT
CREATE OR ALTER PROCEDURE dbo.sp_HoiVien_LichSu @MaHV VARCHAR(20), @TuNgay DATE = NULL, @DenNgay DATE = NULL AS
BEGIN
    SET NOCOUNT ON;
    SET @DenNgay = ISNULL(@DenNgay, CAST(SYSDATETIME() AS DATE));
    SET @TuNgay  = ISNULL(@TuNgay, DATEADD(MONTH, -6, @DenNgay));
    IF @TuNgay > @DenNgay THROW 50002, N'Từ ngày phải nhỏ hơn hoặc bằng đến ngày.', 1;
    DECLARE @Den DATETIME2(0) = DATEADD(DAY, 1, CAST(@DenNgay AS DATETIME2(0)));

    -- Lấy danh sách gói của hội viên trước (vài dòng), rồi mới tìm check-in/lịch PT theo MaDK:
    -- tránh để optimizer quét cả bảng LICHHEN_PT/CHECKIN theo khoảng ngày rồi mới lọc theo hội viên.
    DECLARE @Goi TABLE (MaDK VARCHAR(20) PRIMARY KEY);
    INSERT @Goi SELECT g.MaDK FROM dbo.HOADON hd JOIN dbo.GOI_DANGKY g ON g.MaHD = hd.MaHD WHERE hd.MaHV = @MaHV;

    SELECT c.MaCheckIn, c.TGVao, c.TGRa, c.TuDongDong, tb.MaCN, cn.TenCN, c.MaTB, c.MaDK
    FROM @Goi g
    JOIN dbo.CHECKIN c ON c.MaDK = g.MaDK
    JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB
    JOIN dbo.CHINHANH cn ON cn.MaCN = tb.MaCN
    WHERE c.TGVao >= @TuNgay AND c.TGVao < @Den
    ORDER BY c.TGVao DESC;

    SELECT lh.MaLH, lh.TGBatDau, lh.TGKetThuc, lh.TrangThai, lh.DiemDanhGia, lh.LyDoHuy,
           lh.MaNV, HLV = nv.HoTen, lh.MaCN, cn.TenCN, lh.MaDK
    FROM @Goi g
    JOIN dbo.LICHHEN_PT lh ON lh.MaDK = g.MaDK
    JOIN dbo.NHANVIEN nv ON nv.MaNV = lh.MaNV
    JOIN dbo.CHINHANH cn ON cn.MaCN = lh.MaCN
    WHERE lh.TGBatDau >= @TuNgay AND lh.TGBatDau < DATEADD(DAY, 30, @Den)
    ORDER BY lh.TGBatDau DESC;
END
GO

/* ============================ LỊCH PT ============================ */
-- Gói còn hạn và còn buổi PT của hội viên
CREATE OR ALTER PROCEDURE dbo.sp_LichPT_GoiConBuoi @MaHV VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    SELECT g.MaDK, g.TenGoi, g.NgayBatDau, g.NgayHetHan, g.SoBuoiPT, g.SoBuoiConLai, CNMua = cn.MaCN
    FROM dbo.vw_App_GoiDangKy g
    OUTER APPLY (SELECT TOP (1) ls.MaCN FROM dbo.LICHSU_CONGTAC ls
                 WHERE ls.MaNV = g.MaNV AND ls.TuNgay <= g.NgayLap AND (ls.DenNgay IS NULL OR g.NgayLap < ls.DenNgay)
                 ORDER BY ls.TuNgay DESC) cn
    WHERE g.MaHV = @MaHV AND g.TrangThai = N'Đang hoạt động' AND g.SoBuoiPT > 0 AND g.SoBuoiConLai > 0
      AND g.NgayHetHan > CAST(SYSDATETIME() AS DATE)
    ORDER BY g.NgayHetHan;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_LichPT_LichHLV @MaNV VARCHAR(20), @Ngay DATE AS
BEGIN
    SET NOCOUNT ON;
    SELECT lh.MaLH, lh.TGBatDau, lh.TGKetThuc, lh.TrangThai, hd.MaHV, HoiVien = hv.HoTen, lh.MaCN
    FROM dbo.LICHHEN_PT lh
    JOIN dbo.GOI_DANGKY g ON g.MaDK = lh.MaDK
    JOIN dbo.HOADON hd ON hd.MaHD = g.MaHD
    LEFT JOIN dbo.HOIVIEN hv ON hv.MaHV = hd.MaHV
    WHERE lh.MaNV = @MaNV AND lh.TrangThai <> N'Đã hủy'
      AND lh.TGBatDau >= @Ngay AND lh.TGBatDau < DATEADD(DAY, 1, CAST(@Ngay AS DATETIME2(0)))
    ORDER BY lh.TGBatDau;
END
GO

-- Hủy lịch: hoàn 1 buổi nếu hủy trước giờ tập ít nhất 4 tiếng
CREATE OR ALTER PROCEDURE dbo.sp_HuyLichPT @MaLH VARCHAR(20), @LyDo NVARCHAR(500) AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF LEN(LTRIM(RTRIM(ISNULL(@LyDo, N'')))) = 0 THROW 50210, N'Phải nhập lý do hủy.', 1;
    DECLARE @Now DATETIME2(0) = SYSDATETIME(), @TG DATETIME2(0), @TT NVARCHAR(30), @MaDK VARCHAR(20), @Hoan BIT;
    BEGIN TRAN;
        SELECT @TG = TGBatDau, @TT = TrangThai, @MaDK = MaDK FROM dbo.LICHHEN_PT WITH (UPDLOCK) WHERE MaLH = @MaLH;
        IF @TT IS NULL THROW 50211, N'Không tìm thấy lịch hẹn.', 1;
        IF @TT <> N'Đã đặt' THROW 50212, N'Chỉ hủy được lịch đang ở trạng thái Đã đặt.', 1;
        SET @Hoan = CASE WHEN DATEDIFF(MINUTE, @Now, @TG) >= 240 THEN 1 ELSE 0 END;
        UPDATE dbo.LICHHEN_PT SET TrangThai = N'Đã hủy', LyDoHuy = @LyDo, TGHuy = @Now WHERE MaLH = @MaLH;
        IF @Hoan = 1
            UPDATE dbo.GOI_DANGKY SET SoBuoiConLai = SoBuoiConLai + 1 WHERE MaDK = @MaDK AND SoBuoiConLai < SoBuoiPT;
    COMMIT;
    SELECT MaLH = @MaLH, HoanBuoi = @Hoan;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_HoanThanhLichPT @MaLH VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @TT NVARCHAR(30), @TG DATETIME2(0);
    SELECT @TT = TrangThai, @TG = TGBatDau FROM dbo.LICHHEN_PT WHERE MaLH = @MaLH;
    IF @TT IS NULL THROW 50211, N'Không tìm thấy lịch hẹn.', 1;
    IF @TT <> N'Đã đặt' THROW 50213, N'Chỉ xác nhận hoàn thành lịch đang ở trạng thái Đã đặt.', 1;
    IF @TG > SYSDATETIME() THROW 50214, N'Buổi tập chưa diễn ra, chưa thể xác nhận hoàn thành.', 1;
    UPDATE dbo.LICHHEN_PT SET TrangThai = N'Đã hoàn thành' WHERE MaLH = @MaLH;
    SELECT MaLH = @MaLH, TrangThai = N'Đã hoàn thành';
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DanhGiaLichPT @MaLH VARCHAR(20), @Diem TINYINT AS
BEGIN
    SET NOCOUNT ON;
    IF @Diem IS NULL OR @Diem NOT BETWEEN 1 AND 5 THROW 50215, N'Điểm đánh giá phải từ 1 đến 5.', 1;
    DECLARE @TT NVARCHAR(30), @Cu TINYINT;
    SELECT @TT = TrangThai, @Cu = DiemDanhGia FROM dbo.LICHHEN_PT WHERE MaLH = @MaLH;
    IF @TT IS NULL THROW 50211, N'Không tìm thấy lịch hẹn.', 1;
    IF @TT <> N'Đã hoàn thành' THROW 50216, N'Chỉ đánh giá buổi đã hoàn thành.', 1;
    IF @Cu IS NOT NULL THROW 50217, N'Buổi này đã được đánh giá.', 1;
    UPDATE dbo.LICHHEN_PT SET DiemDanhGia = @Diem WHERE MaLH = @MaLH;
    SELECT MaLH = @MaLH, DiemDanhGia = @Diem;
END
GO

/* ============================ HÓA ĐƠN ============================ */
-- Lập hóa đơn "Chờ thanh toán". Chi nhánh = chi nhánh công tác hiện tại của nhân viên lập.
CREATE OR ALTER PROCEDURE dbo.sp_HoaDon_Tao
    @MaNV VARCHAR(20), @MaHV VARCHAR(20) = NULL, @GiamGia DECIMAL(18,2) = 0,
    @ChiTiet dbo.tt_ChiTietHoaDon READONLY
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @MaHV = NULLIF(LTRIM(RTRIM(@MaHV)), '');
    SET @GiamGia = ISNULL(@GiamGia, 0);
    DECLARE @MaCN VARCHAR(20) = (SELECT TOP (1) MaCN FROM dbo.LICHSU_CONGTAC WHERE MaNV = @MaNV AND DenNgay IS NULL ORDER BY TuNgay DESC);
    IF @MaCN IS NULL THROW 50301, N'Nhân viên lập hóa đơn không tồn tại hoặc không thuộc chi nhánh nào.', 1;
    IF NOT EXISTS (SELECT 1 FROM @ChiTiet) THROW 50304, N'Hóa đơn phải có ít nhất một dòng.', 1;
    IF EXISTS (SELECT 1 FROM @ChiTiet WHERE SoLuong <= 0 OR (MaGoi IS NULL AND MaSP IS NULL) OR (MaGoi IS NOT NULL AND MaSP IS NOT NULL))
        THROW 50305, N'Mỗi dòng phải là một gói hoặc một sản phẩm, số lượng lớn hơn 0.', 1;
    IF EXISTS (SELECT 1 FROM @ChiTiet c WHERE c.MaGoi IS NOT NULL AND NOT EXISTS
               (SELECT 1 FROM dbo.GOIDICHVU g WHERE g.MaGoi = c.MaGoi AND g.TrangThai IN (N'Đang bán', N'Dang ban')))
        THROW 50306, N'Có gói dịch vụ không tồn tại hoặc đã ngừng bán.', 1;
    IF EXISTS (SELECT 1 FROM @ChiTiet c WHERE c.MaSP IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.SANPHAM s WHERE s.MaSP = c.MaSP))
        THROW 50307, N'Có sản phẩm không tồn tại.', 1;
    IF EXISTS (SELECT 1 FROM @ChiTiet WHERE MaGoi IS NOT NULL) AND @MaHV IS NULL
        THROW 50308, N'Hóa đơn bán gói dịch vụ phải gắn với một hội viên.', 1;
    IF @MaHV IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE MaHV = @MaHV)
        THROW 50001, N'Không tìm thấy hội viên.', 1;
    IF EXISTS (SELECT 1 FROM @ChiTiet c JOIN dbo.TONKHO t ON t.MaSP = c.MaSP AND t.MaCN = @MaCN
               GROUP BY c.MaSP, t.SoLuongTon HAVING SUM(c.SoLuong) > t.SoLuongTon)
       OR EXISTS (SELECT 1 FROM @ChiTiet c WHERE c.MaSP IS NOT NULL
                  AND NOT EXISTS (SELECT 1 FROM dbo.TONKHO t WHERE t.MaSP = c.MaSP AND t.MaCN = @MaCN))
        THROW 50303, N'Không đủ tồn kho tại chi nhánh cho một hoặc nhiều sản phẩm.', 1;

    DECLARE @MaHD VARCHAR(20) = 'HD' + RIGHT('0000000000' + CAST(NEXT VALUE FOR dbo.seq_App_HoaDon AS VARCHAR(18)), 10);
    DECLARE @Tong DECIMAL(18,2);
    BEGIN TRAN;
        INSERT dbo.HOADON(MaHD, NgayLap, GiamGia, TongTien, TrangThai, MaHV, MaNV)
        VALUES (@MaHD, CAST(SYSDATETIME() AS DATE), 0, 0, N'Chờ thanh toán', @MaHV, @MaNV);

        -- Mỗi gói là một dòng SoLuong = 1 (nhân bản dòng nếu ứng dụng gửi số lượng > 1)
        INSERT dbo.CT_HOADON(MaHD, STT, SoLuong, DonGia, MaGoi, MaSP)
        SELECT @MaHD, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)),
               CASE WHEN c.MaGoi IS NOT NULL THEN 1 ELSE c.SoLuong END,
               COALESCE(g.GiaTien, s.GiaBan), c.MaGoi, c.MaSP
        FROM @ChiTiet c
        LEFT JOIN dbo.GOIDICHVU g ON g.MaGoi = c.MaGoi
        LEFT JOIN dbo.SANPHAM s ON s.MaSP = c.MaSP
        CROSS APPLY (SELECT TOP (CASE WHEN c.MaGoi IS NOT NULL THEN c.SoLuong ELSE 1 END) 1 x
                     FROM (VALUES(1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) v(x)) k;

        SET @Tong = (SELECT SUM(SoLuong * DonGia) FROM dbo.CT_HOADON WHERE MaHD = @MaHD);
        IF @GiamGia < 0 OR @GiamGia >= @Tong THROW 50309, N'Giảm giá phải từ 0 và nhỏ hơn tổng tiền hàng.', 1;
        UPDATE dbo.HOADON SET GiamGia = @GiamGia, TongTien = @Tong - @GiamGia WHERE MaHD = @MaHD;
    COMMIT;
    SELECT MaHD = @MaHD, MaCN = @MaCN, TamTinh = @Tong, GiamGia = @GiamGia, TongTien = @Tong - @GiamGia;
END
GO

-- RS1: thông tin hóa đơn; RS2: các dòng
CREATE OR ALTER PROCEDURE dbo.sp_HoaDon_ChiTiet @MaHD VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.HOADON WHERE MaHD = @MaHD) THROW 50310, N'Không tìm thấy hóa đơn.', 1;
    SELECT hd.MaHD, NgayLap = CAST(hd.NgayLap AS DATETIME2(0)), hd.GiamGia, hd.TongTien, hd.TrangThai, hd.MaHV, HoiVien = hv.HoTen,
           hd.MaNV, NhanVien = nv.HoTen, MaCN = ls.MaCN, cn.TenCN
    FROM dbo.HOADON hd JOIN dbo.NHANVIEN nv ON nv.MaNV = hd.MaNV
    OUTER APPLY (SELECT TOP (1) x.MaCN FROM dbo.LICHSU_CONGTAC x
                 WHERE x.MaNV = hd.MaNV AND x.TuNgay <= hd.NgayLap AND (x.DenNgay IS NULL OR hd.NgayLap < x.DenNgay)
                 ORDER BY x.TuNgay DESC) ls
    LEFT JOIN dbo.CHINHANH cn ON cn.MaCN = ls.MaCN
    LEFT JOIN dbo.HOIVIEN hv ON hv.MaHV = hd.MaHV
    WHERE hd.MaHD = @MaHD;
    SELECT ct.STT, ct.MaGoi, ct.MaSP, Ten = COALESCE(g.TenGoi, s.TenSP), ct.SoLuong, ct.DonGia, ThanhTien = ct.SoLuong * ct.DonGia
    FROM dbo.CT_HOADON ct LEFT JOIN dbo.GOIDICHVU g ON g.MaGoi = ct.MaGoi LEFT JOIN dbo.SANPHAM s ON s.MaSP = ct.MaSP
    WHERE ct.MaHD = @MaHD ORDER BY ct.STT;
END
GO

/* Phần chung của thanh toán (gọi bên trong giao dịch của sp_ThanhToanHoaDon):
   ghi THANHTOAN, đổi trạng thái, trừ kho nguyên tử + ghi nhật ký, kích hoạt gói (nối tiếp gói cùng dịch vụ còn hạn). */
CREATE OR ALTER PROCEDURE dbo.sp__ThanhToan_KichHoat
    @MaHD VARCHAR(20), @HinhThuc NVARCHAR(30), @MaGiaoDich VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @TT NVARCHAR(30), @Tong DECIMAL(18,2), @MaHV VARCHAR(15), @MaNV VARCHAR(20), @NgayLap DATE, @MaCN VARCHAR(20);
    DECLARE @Now DATETIME2(0) = SYSDATETIME(), @Today DATE = CAST(SYSDATETIME() AS DATE);
    SELECT @TT = TrangThai, @Tong = TongTien, @MaHV = MaHV, @MaNV = MaNV, @NgayLap = NgayLap
    FROM dbo.HOADON WITH (UPDLOCK, HOLDLOCK) WHERE MaHD = @MaHD;
    IF @TT IS NULL THROW 50310, N'Không tìm thấy hóa đơn.', 1;
    IF @TT <> N'Chờ thanh toán' THROW 50311, N'Hóa đơn không ở trạng thái Chờ thanh toán.', 1;
    IF @HinhThuc NOT IN (N'Tiền mặt', N'VNPay', N'Thẻ') THROW 50312, N'Hình thức thanh toán chỉ nhận Tiền mặt, VNPay hoặc Thẻ.', 1;
    IF @HinhThuc <> N'Tiền mặt' AND NULLIF(LTRIM(RTRIM(@MaGiaoDich)), '') IS NULL
        THROW 50302, N'Thanh toán VNPay/Thẻ phải có mã giao dịch.', 1;
    SELECT TOP (1) @MaCN = MaCN FROM dbo.LICHSU_CONGTAC
    WHERE MaNV = @MaNV AND TuNgay <= @NgayLap AND (DenNgay IS NULL OR @NgayLap < DenNgay) ORDER BY TuNgay DESC;

    IF @Tong > 0
        INSERT dbo.THANHTOAN(MaTT, HinhThuc, MaGiaoDich, SoTien, ThoiDiem, KetQua, MaHD)
        VALUES ('TT' + RIGHT('000000000000' + CAST(NEXT VALUE FOR dbo.seq_App_ThanhToan AS VARCHAR(18)), 12),
                @HinhThuc, NULLIF(LTRIM(RTRIM(@MaGiaoDich)), ''), @Tong, @Now, N'Thành công', @MaHD);
    UPDATE dbo.HOADON SET TrangThai = N'Đã thanh toán' WHERE MaHD = @MaHD;

    -- Trừ kho: chỉ thành công khi đủ hàng tại thời điểm trừ
    DECLARE @SoDongSP INT = (SELECT COUNT(DISTINCT MaSP) FROM dbo.CT_HOADON WHERE MaHD = @MaHD AND MaSP IS NOT NULL);
    IF @SoDongSP > 0
    BEGIN
        ;WITH sl AS (SELECT MaSP, SL = SUM(SoLuong) FROM dbo.CT_HOADON WHERE MaHD = @MaHD AND MaSP IS NOT NULL GROUP BY MaSP)
        UPDATE tk SET SoLuongTon = tk.SoLuongTon - sl.SL
        FROM dbo.TONKHO tk JOIN sl ON sl.MaSP = tk.MaSP
        WHERE tk.MaCN = @MaCN AND tk.SoLuongTon >= sl.SL;
        IF @@ROWCOUNT < @SoDongSP THROW 50303, N'Không đủ tồn kho tại chi nhánh cho một hoặc nhiều sản phẩm.', 1;

        INSERT dbo.NHATKY_TONKHO(MaNK, LoaiThayDoi, SLThayDoi, ThoiDiem, LyDo, MaCN, MaSP, MaHD, MaNV)
        SELECT 'NK' + RIGHT('000000000000' + CAST(NEXT VALUE FOR dbo.seq_App_NhatKy AS VARCHAR(18)), 12),
               N'Bán', -x.SL, @Now, N'Bán theo hóa đơn ' + @MaHD, @MaCN, x.MaSP, @MaHD, @MaNV
        FROM (SELECT MaSP, SL = SUM(SoLuong) FROM dbo.CT_HOADON WHERE MaHD = @MaHD AND MaSP IS NOT NULL GROUP BY MaSP) x;
    END

    -- Kích hoạt gói: gói mới nối tiếp gói cùng dịch vụ còn hiệu lực của hội viên
    INSERT dbo.GOI_DANGKY(MaDK, NgayBatDau, SoBuoiPT, SoBuoiConLai, TrangThai, MaHD, STT)
    SELECT 'DK' + RIGHT('0000000000' + CAST(NEXT VALUE FOR dbo.seq_App_DangKy AS VARCHAR(18)), 10),
           bd.NgayBatDau, g.SoBuoiPT, g.SoBuoiPT, N'Đang hoạt động', ct.MaHD, ct.STT
    FROM dbo.CT_HOADON ct JOIN dbo.GOIDICHVU g ON g.MaGoi = ct.MaGoi
    CROSS APPLY (SELECT NgayBatDau = ISNULL((SELECT MAX(x.NgayHetHan) FROM dbo.vw_App_GoiDangKy x
                                             WHERE x.MaHV = @MaHV AND x.MaDV = g.MaDV AND x.TrangThai = N'Đang hoạt động'
                                               AND x.NgayHetHan > @Today), @Today)) bd
    WHERE ct.MaHD = @MaHD AND ct.MaGoi IS NOT NULL;
END
GO

/* ============================ BÁO CÁO ============================ */
-- Số lượt vào và số người có mặt theo giờ tại chi nhánh (chi nhánh lấy qua THIETBI)
CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_LapDayTheoGio @MaCN VARCHAR(20), @Ngay DATE AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @SucChua INT = (SELECT SucChua FROM dbo.CHINHANH WHERE MaCN = @MaCN);
    IF @SucChua IS NULL THROW 50401, N'Không tìm thấy chi nhánh.', 1;
    DECLARE @D0 DATETIME2(0) = @Ngay, @D1 DATETIME2(0) = DATEADD(DAY, 1, CAST(@Ngay AS DATETIME2(0)));

    ;WITH gio AS (SELECT TOP (18) Gio = ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) + 4 FROM sys.all_objects),
          ci AS (SELECT c.TGVao, c.TGRa FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB
                 WHERE tb.MaCN = @MaCN AND c.TGVao >= @D0 AND c.TGVao < @D1)
    SELECT g.Gio,
           KhungGio = RIGHT('0' + CAST(g.Gio AS VARCHAR), 2) + ':00-' + RIGHT('0' + CAST(g.Gio + 1 AS VARCHAR), 2) + ':00',
           SoLuotVao = (SELECT COUNT(*) FROM ci WHERE DATEPART(HOUR, ci.TGVao) = g.Gio),
           SoCoMat   = (SELECT COUNT(*) FROM ci WHERE ci.TGVao < DATEADD(HOUR, g.Gio + 1, @D0)
                                                 AND (ci.TGRa IS NULL OR ci.TGRa > DATEADD(HOUR, g.Gio, @D0))),
           SucChua = @SucChua
    INTO #kq FROM gio g;

    SELECT Gio, KhungGio, SoLuotVao, SoCoMat, SucChua, TyLeLapDay = CAST(100.0 * SoCoMat / SucChua AS DECIMAL(5,1))
    FROM #kq ORDER BY Gio;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_PhanBoHang AS
BEGIN
    SET NOCOUNT ON;
    ;WITH x AS (SELECT TenHang = ISNULL(h.TenHang, N'Chưa có hạng'), ThuTu = ISNULL(h.NguongDuoi, -1)
                FROM dbo.LOYALTY l LEFT JOIN dbo.HANG h ON h.MaHang = l.MaHang)
    SELECT TenHang, SoHoiVien = COUNT(*), TyLe = CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))
    FROM x GROUP BY TenHang, ThuTu ORDER BY ThuTu;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_GoiDoanhThuCao @SoThang INT = 6, @Top INT = 10 AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Tu DATE = DATEADD(MONTH, -ISNULL(@SoThang, 6), CAST(SYSDATETIME() AS DATE));
    SELECT TOP (ISNULL(@Top, 10)) g.MaGoi, g.TenGoi, dv.NhomDV, SoLuotBan = COUNT(*), DoanhThu = SUM(ct.SoLuong * ct.DonGia)
    FROM dbo.CT_HOADON ct JOIN dbo.HOADON hd ON hd.MaHD = ct.MaHD
    JOIN dbo.GOIDICHVU g ON g.MaGoi = ct.MaGoi JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
    WHERE hd.TrangThai = N'Đã thanh toán' AND hd.NgayLap >= @Tu
    GROUP BY g.MaGoi, g.TenGoi, dv.NhomDV
    ORDER BY DoanhThu DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_TonKho @MaCN VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    SELECT tk.MaSP, sp.TenSP, sp.LoaiSP, tk.SoLuongTon, tk.NguongToiThieu,
           CanhBao = CAST(CASE WHEN tk.SoLuongTon < tk.NguongToiThieu THEN 1 ELSE 0 END AS BIT)
    FROM dbo.TONKHO tk JOIN dbo.SANPHAM sp ON sp.MaSP = tk.MaSP
    WHERE tk.MaCN = @MaCN
    ORDER BY CASE WHEN tk.SoLuongTon < tk.NguongToiThieu THEN 0 ELSE 1 END, tk.SoLuongTon;
END
GO

-- Hội viên có gói sắp hết hạn trong @SoNgay ngày tới (theo chi nhánh bán gói) và chưa gia hạn
CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_HoiVienSapHetHan @MaCN VARCHAR(20), @SoNgay INT = 14 AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @Den DATE = DATEADD(DAY, ISNULL(@SoNgay, 14), @Today);
    SELECT TOP (500) g.MaHV, hv.HoTen, hv.SDT, g.MaDK, dv.NhomDV, g.NgayHetHan,
           SoNgayConLai = DATEDIFF(DAY, @Today, g.NgayHetHan)
    FROM dbo.vw_App_GoiDangKy g
    JOIN dbo.HOIVIEN hv ON hv.MaHV = g.MaHV
    JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
    JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = g.MaNV AND ls.TuNgay <= g.NgayLap AND (ls.DenNgay IS NULL OR g.NgayLap < ls.DenNgay)
    WHERE ls.MaCN = @MaCN AND g.TrangThai = N'Đang hoạt động'
      AND g.NgayHetHan > @Today AND g.NgayHetHan <= @Den
      AND NOT EXISTS (SELECT 1 FROM dbo.vw_App_GoiDangKy n WHERE n.MaHV = g.MaHV AND n.MaDV = g.MaDV
                      AND n.TrangThai = N'Đang hoạt động' AND n.NgayBatDau >= g.NgayHetHan)
    ORDER BY g.NgayHetHan;
END
GO

/* ============================ NHÂN SỰ ============================ */
-- Đóng bản ghi công tác hiện tại, mở bản ghi mới; trả về các lịch "Đã đặt" tại chi nhánh cũ cần xử lý
CREATE OR ALTER PROCEDURE dbo.sp_NhanSu_DieuChuyen @MaNV VARCHAR(20), @MaCNMoi VARCHAR(20), @NgayHieuLuc DATE AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @MaCNCu VARCHAR(20), @TuNgay DATE;
    IF NOT EXISTS (SELECT 1 FROM dbo.CHINHANH WHERE MaCN = @MaCNMoi) THROW 50501, N'Chi nhánh mới không tồn tại.', 1;
    BEGIN TRAN;
        SELECT @MaCNCu = MaCN, @TuNgay = TuNgay FROM dbo.LICHSU_CONGTAC WITH (UPDLOCK, HOLDLOCK)
        WHERE MaNV = @MaNV AND DenNgay IS NULL;
        IF @MaCNCu IS NULL THROW 50502, N'Nhân viên không tồn tại hoặc không có bản ghi công tác đang hiệu lực.', 1;
        IF @MaCNCu = @MaCNMoi THROW 50503, N'Nhân viên đang công tác tại chi nhánh này.', 1;
        IF @NgayHieuLuc IS NULL OR @NgayHieuLuc <= @TuNgay THROW 50504, N'Ngày hiệu lực phải sau ngày bắt đầu của bản ghi công tác hiện tại.', 1;

        UPDATE dbo.LICHSU_CONGTAC SET DenNgay = @NgayHieuLuc WHERE MaNV = @MaNV AND TuNgay = @TuNgay;
        INSERT dbo.LICHSU_CONGTAC(MaNV, TuNgay, DenNgay, MaCN) VALUES (@MaNV, @NgayHieuLuc, NULL, @MaCNMoi);
    COMMIT;

    SELECT lh.MaLH, lh.TGBatDau, lh.TGKetThuc, hd.MaHV, HoiVien = hv.HoTen, lh.MaCN
    FROM dbo.LICHHEN_PT lh
    JOIN dbo.GOI_DANGKY g ON g.MaDK = lh.MaDK
    JOIN dbo.HOADON hd ON hd.MaHD = g.MaHD
    LEFT JOIN dbo.HOIVIEN hv ON hv.MaHV = hd.MaHV
    WHERE lh.MaNV = @MaNV AND lh.MaCN = @MaCNCu AND lh.TrangThai = N'Đã đặt' AND lh.TGBatDau >= @NgayHieuLuc
    ORDER BY lh.TGBatDau;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_NhanSu_LichSuCongTac @MaNV VARCHAR(20) AS
BEGIN
    SET NOCOUNT ON;
    SELECT ls.MaNV, nv.HoTen, nv.ChucVu, ls.TuNgay, ls.DenNgay, ls.MaCN, cn.TenCN
    FROM dbo.LICHSU_CONGTAC ls JOIN dbo.NHANVIEN nv ON nv.MaNV = ls.MaNV JOIN dbo.CHINHANH cn ON cn.MaCN = ls.MaCN
    WHERE ls.MaNV = @MaNV ORDER BY ls.TuNgay DESC;
END
GO

/* ============================ HỖ TRỢ DEMO ============================ */
-- Hội viên đang hoạt động có gói còn hạn hôm nay, chưa có lượt check-in mở trong ngày.
-- MaTBGoiY: máy quét đang hoạt động tại chi nhánh bán gói.
CREATE OR ALTER PROCEDURE dbo.sp_Demo_HoiVienMau @Top INT = 20 AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today DATE = CAST(SYSDATETIME() AS DATE);
    ;WITH x AS (
        SELECT g.MaHV, hv.HoTen, dv.NhomDV, g.NgayHetHan, CNMua = ls.MaCN,
               rn = ROW_NUMBER() OVER (PARTITION BY g.MaHV ORDER BY g.NgayHetHan DESC)
        FROM dbo.vw_App_GoiDangKy g
        JOIN dbo.HOIVIEN hv ON hv.MaHV = g.MaHV
        JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
        JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = g.MaNV AND ls.TuNgay <= g.NgayLap AND (ls.DenNgay IS NULL OR g.NgayLap < ls.DenNgay)
        WHERE hv.TrangThai = N'Đang hoạt động' AND g.TrangThai = N'Đang hoạt động'
          AND g.NgayBatDau <= @Today AND g.NgayHetHan > @Today
          AND EXISTS (SELECT 1 FROM dbo.CHINHANH_DICHVU cd WHERE cd.MaCN = ls.MaCN AND cd.MaDV = g.MaDV)
          AND NOT EXISTS (SELECT 1 FROM dbo.GOI_DANGKY g2 JOIN dbo.HOADON h2 ON h2.MaHD = g2.MaHD
                          JOIN dbo.CHECKIN c ON c.MaDK = g2.MaDK
                          WHERE h2.MaHV = g.MaHV AND c.TGRa IS NULL AND c.TGVao >= @Today))
    SELECT TOP (ISNULL(@Top, 20)) MaHV, HoTen, NhomDV, NgayHetHan, CNMua,
           MaTBGoiY = (SELECT TOP 1 MaTB FROM dbo.THIETBI t
                       WHERE t.MaCN = x.CNMua AND t.TrangThai IN (N'Hoạt động', N'Đang hoạt động', N'Dang hoat dong')
                       ORDER BY CASE WHEN t.LoaiTB LIKE N'%quét%' OR t.LoaiTB LIKE N'%quet%' THEN 0 ELSE 1 END, t.MaTB)
    FROM x WHERE rn = 1
    ORDER BY CHECKSUM(MaHV, @Today);
END
GO

/* Chuẩn bị demo đặt lịch đồng thời: 1 HLV + 1 khung giờ trống ngày mai,
   và @SoYeuCau gói còn buổi PT của các hội viên KHÁC NHAU rảnh khung đó.
   RS1: khung giờ mục tiêu; RS2: danh sách gói. */
CREATE OR ALTER PROCEDURE dbo.sp_Demo_ChuanBiDatLich @SoYeuCau INT = 20 AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Mai DATE = DATEADD(DAY, 1, CAST(SYSDATETIME() AS DATE));
    DECLARE @MaNV VARCHAR(20), @MaCN VARCHAR(20), @TG DATETIME2(0);

    SELECT TOP 1 @MaNV = ls.MaNV, @MaCN = ls.MaCN, @TG = DATEADD(HOUR, h.Gio, CAST(@Mai AS DATETIME2(0)))
    FROM dbo.LICHSU_CONGTAC ls JOIN dbo.vw_App_HLV nv ON nv.MaNV = ls.MaNV
    JOIN dbo.CHINHANH cn ON cn.MaCN = ls.MaCN
    CROSS JOIN (VALUES (20),(19),(7),(13),(14)) h(Gio)
    WHERE ls.DenNgay IS NULL AND ls.TuNgay <= @Mai
      AND CAST(DATEADD(HOUR, h.Gio, CAST('00:00' AS TIME(0))) AS TIME(0)) >= cn.GioMoCua
      AND CAST(DATEADD(HOUR, h.Gio + 1, CAST('00:00' AS TIME(0))) AS TIME(0)) <= cn.GioDongCua
      AND NOT EXISTS (SELECT 1 FROM dbo.LICHHEN_PT x WHERE x.MaNV = ls.MaNV AND x.TrangThai <> N'Đã hủy'
                      AND x.TGBatDau < DATEADD(HOUR, h.Gio + 1, CAST(@Mai AS DATETIME2(0)))
                      AND x.TGKetThuc > DATEADD(HOUR, h.Gio, CAST(@Mai AS DATETIME2(0))))
    ORDER BY ls.MaCN, ls.MaNV, h.Gio DESC;

    IF @MaNV IS NULL THROW 50601, N'Không tìm được khung giờ trống để demo.', 1;
    SELECT MaNV = @MaNV, MaCN = @MaCN, TGBatDau = @TG, TGKetThuc = DATEADD(MINUTE, 60, @TG);

    ;WITH g AS (
        SELECT gd.MaDK, gd.MaHV, rn = ROW_NUMBER() OVER (PARTITION BY gd.MaHV ORDER BY gd.MaDK)
        FROM dbo.vw_App_GoiDangKy gd
        JOIN dbo.HOIVIEN hv ON hv.MaHV = gd.MaHV AND hv.TrangThai = N'Đang hoạt động'
        WHERE gd.TrangThai = N'Đang hoạt động' AND gd.SoBuoiPT > 0 AND gd.SoBuoiConLai > 0
          AND gd.NgayBatDau <= @Mai AND gd.NgayHetHan > @Mai
          AND NOT EXISTS (SELECT 1 FROM dbo.LICHHEN_PT x JOIN dbo.GOI_DANGKY g2 ON g2.MaDK = x.MaDK
                          JOIN dbo.HOADON h2 ON h2.MaHD = g2.MaHD
                          WHERE h2.MaHV = gd.MaHV AND x.TrangThai <> N'Đã hủy'
                            AND x.TGBatDau < DATEADD(MINUTE, 60, @TG) AND x.TGKetThuc > @TG))
    SELECT TOP (ISNULL(@SoYeuCau, 20)) MaDK, MaHV FROM g WHERE rn = 1 ORDER BY MaHV;
END
GO

-- Xóa các lịch "Đã đặt" của HLV tại khung demo và trả lại buổi cho gói
CREATE OR ALTER PROCEDURE dbo.sp_Demo_DonDepDatLich @MaNV VARCHAR(20), @TGBatDau DATETIME2(0) AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @TGBatDau <= SYSDATETIME() THROW 50602, N'Chỉ dọn dẹp lịch demo ở tương lai.', 1;
    BEGIN TRAN;
        DECLARE @x TABLE (MaDK VARCHAR(20));
        DELETE dbo.LICHHEN_PT OUTPUT deleted.MaDK INTO @x
        WHERE MaNV = @MaNV AND TGBatDau = @TGBatDau AND TrangThai = N'Đã đặt';
        UPDATE g SET SoBuoiConLai = CASE WHEN g.SoBuoiConLai + c.n > g.SoBuoiPT THEN g.SoBuoiPT ELSE g.SoBuoiConLai + c.n END
        FROM dbo.GOI_DANGKY g JOIN (SELECT MaDK, n = COUNT(*) FROM @x GROUP BY MaDK) c ON c.MaDK = g.MaDK;
    COMMIT;
    SELECT SoLichDaXoa = (SELECT COUNT(*) FROM @x);
END
GO