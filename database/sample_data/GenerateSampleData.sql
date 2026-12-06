/*
    FitLife Hub - du lieu mau de kiem thu

    Dieu kien:
    - Chay sau 1_CreateTables.sql va 2_AddConstraints.sql.
    - Chon dung database FitLifeHub truoc khi chay.
    - Ma TEST-* duoc danh rieng cho du lieu mau.

    Script co the chay lai: cac dong co khoa chinh da ton tai se duoc bo qua.
    Du lieu co dinh de ket qua kiem thu tai lap duoc, khong dung gia tri random.
*/

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'dbo.CHINHANH', N'U') IS NULL
   OR OBJECT_ID(N'dbo.DICHVU', N'U') IS NULL
   OR OBJECT_ID(N'dbo.CHINHANH_DICHVU', N'U') IS NULL
   OR OBJECT_ID(N'dbo.GOIDICHVU', N'U') IS NULL
   OR OBJECT_ID(N'dbo.SANPHAM', N'U') IS NULL
   OR OBJECT_ID(N'dbo.THIETBI', N'U') IS NULL
   OR OBJECT_ID(N'dbo.NHANVIEN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.LICHSU_CONGTAC', N'U') IS NULL
   OR OBJECT_ID(N'dbo.LICHSU_LUONG', N'U') IS NULL
   OR OBJECT_ID(N'dbo.HOIVIEN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.HANG', N'U') IS NULL
   OR OBJECT_ID(N'dbo.LOYALTY', N'U') IS NULL
   OR OBJECT_ID(N'dbo.CHITIEU_KY', N'U') IS NULL
   OR OBJECT_ID(N'dbo.LICHSU_HANG', N'U') IS NULL
   OR OBJECT_ID(N'dbo.HOADON', N'U') IS NULL
   OR OBJECT_ID(N'dbo.THANHTOAN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.CT_HOADON', N'U') IS NULL
   OR OBJECT_ID(N'dbo.HOANTIEN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.CT_HOANTIEN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.GOI_DANGKY', N'U') IS NULL
   OR OBJECT_ID(N'dbo.CHECKIN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.DIEUCHINH_CHECKIN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.LICHHEN_PT', N'U') IS NULL
   OR OBJECT_ID(N'dbo.TONKHO', N'U') IS NULL
   OR OBJECT_ID(N'dbo.NHATKY_TONKHO', N'U') IS NULL
BEGIN
    ;THROW 50001, N'Chua tao du day cac bang. Hay chay 1_CreateTables.sql truoc.', 1;
END;

BEGIN TRY
    BEGIN TRANSACTION;

    /* 1. Du lieu nen */
    INSERT dbo.CHINHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua)
    SELECT v.MaCN, v.TenCN, v.DiaChi, v.SDT, v.GioMoCua, v.GioDongCua, v.SucChua
    FROM (VALUES
        ('TEST-CN-01', N'FitLife Quan 1', N'12 Nguyen Hue, Quan 1', '0280000001', '06:00', '22:00', 150),
        ('TEST-CN-02', N'FitLife Thu Duc', N'25 Vo Van Ngan, Thu Duc', '0280000002', '05:30', '21:30', 120)
    ) AS v(MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.CHINHANH t WHERE t.MaCN = v.MaCN);

    INSERT dbo.DICHVU (MaDV, TenDV, NhomDV)
    SELECT v.MaDV, v.TenDV, v.NhomDV
    FROM (VALUES
        ('TEST-DV-01', N'Tap gym', N'Tap luyen'),
        ('TEST-DV-02', N'Huan luyen ca nhan', N'PT')
    ) AS v(MaDV, TenDV, NhomDV)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.DICHVU t WHERE t.MaDV = v.MaDV);

    INSERT dbo.SANPHAM (MaSP, TenSP, LoaiSP, GiaBan)
    SELECT v.MaSP, v.TenSP, v.LoaiSP, v.GiaBan
    FROM (VALUES
        ('TEST-SP-01', N'Nuoc uong', N'Do uong', CAST(15000 AS DECIMAL(18,2))),
        ('TEST-SP-02', N'Khan tap', N'Phu kien', CAST(30000 AS DECIMAL(18,2))),
        ('TEST-SP-03', N'Binh nuoc', N'Phu kien', CAST(120000 AS DECIMAL(18,2)))
    ) AS v(MaSP, TenSP, LoaiSP, GiaBan)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.SANPHAM t WHERE t.MaSP = v.MaSP);

    INSERT dbo.HANG (MaHang, TenHang, NguongDuoi, NguongTren)
    SELECT v.MaHang, v.TenHang, v.NguongDuoi, v.NguongTren
    FROM (VALUES
        ('TEST-HANG-01', N'Dong', CAST(0 AS DECIMAL(18,2)), CAST(4999999 AS DECIMAL(18,2))),
        ('TEST-HANG-02', N'Bac', CAST(5000000 AS DECIMAL(18,2)), CAST(19999999 AS DECIMAL(18,2))),
        ('TEST-HANG-03', N'Vang', CAST(20000000 AS DECIMAL(18,2)), CAST(999999999 AS DECIMAL(18,2)))
    ) AS v(MaHang, TenHang, NguongDuoi, NguongTren)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.HANG t WHERE t.MaHang = v.MaHang);

    INSERT dbo.NHANVIEN (MaNV, HoTen, SDT, ChucVu)
    SELECT v.MaNV, v.HoTen, v.SDT, v.ChucVu
    FROM (VALUES
        ('TEST-NV-01', N'Nguyen An', '0900000001', N'Quan ly'),
        ('TEST-NV-02', N'Tran Binh', '0900000002', N'Huan luyen vien'),
        ('TEST-NV-03', N'Le Chi', '0900000003', N'Le tan')
    ) AS v(MaNV, HoTen, SDT, ChucVu)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.NHANVIEN t WHERE t.MaNV = v.MaNV);

    INSERT dbo.HOIVIEN
        (MaHV, HoTen, CCCD, SDT, Email, GioiTinh, NgaySinh, NgayDangKy, TrangThai)
    SELECT v.MaHV, v.HoTen, v.CCCD, v.SDT, v.Email, v.GioiTinh,
           v.NgaySinh, v.NgayDangKy, v.TrangThai
    FROM (VALUES
        ('TEST-HV-01', N'Pham Minh Anh', '079000000001', '0910000001', 'test.hv01@example.com', N'Nữ', CAST('1995-04-12' AS DATE), CAST('2025-01-10' AS DATE), N'Đang hoạt động'),
        ('TEST-HV-02', N'Vo Quoc Bao', '079000000002', '0910000002', 'test.hv02@example.com', N'Nam', CAST('1992-08-20' AS DATE), CAST('2025-01-12' AS DATE), N'Đang hoạt động'),
        ('TEST-HV-03', N'Dang Thu Ha', '079000000003', '0910000003', NULL, N'Nữ', CAST('2000-02-05' AS DATE), CAST('2025-02-01' AS DATE), N'Tạm khóa')
    ) AS v(MaHV, HoTen, CCCD, SDT, Email, GioiTinh, NgaySinh, NgayDangKy, TrangThai)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.HOIVIEN t WHERE t.MaHV = v.MaHV);

    /* 2. Cac bang phu thuoc du lieu nen */
    INSERT dbo.CHINHANH_DICHVU (MaCN, MaDV)
    SELECT v.MaCN, v.MaDV
    FROM (VALUES
        ('TEST-CN-01', 'TEST-DV-01'),
        ('TEST-CN-01', 'TEST-DV-02'),
        ('TEST-CN-02', 'TEST-DV-01'),
        ('TEST-CN-02', 'TEST-DV-02')
    ) AS v(MaCN, MaDV)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.CHINHANH_DICHVU t
        WHERE t.MaCN = v.MaCN AND t.MaDV = v.MaDV
    );

    INSERT dbo.GOIDICHVU (MaGoi, TenGoi, ThoiHan, SoBuoiPT, GiaTien, TrangThai, MaDV)
    SELECT v.MaGoi, v.TenGoi, v.ThoiHan, v.SoBuoiPT, v.GiaTien, v.TrangThai, v.MaDV
    FROM (VALUES
        ('TEST-GOI-01', N'Goi PT 12 thang', 365, 12, CAST(3500000 AS DECIMAL(18,2)), N'Đang bán', 'TEST-DV-02'),
        ('TEST-GOI-02', N'Goi gym 3 thang', 90, 0, CAST(1500000 AS DECIMAL(18,2)), N'Đang bán', 'TEST-DV-01')
    ) AS v(MaGoi, TenGoi, ThoiHan, SoBuoiPT, GiaTien, TrangThai, MaDV)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.GOIDICHVU t WHERE t.MaGoi = v.MaGoi);

    INSERT dbo.THIETBI (MaTB, LoaiTB, ViTri, TrangThai, MaCN)
    SELECT v.MaTB, v.LoaiTB, v.ViTri, v.TrangThai, v.MaCN
    FROM (VALUES
        ('TEST-TB-01', N'May quet the', N'Cong vao', N'Đang hoạt động', 'TEST-CN-01'),
        ('TEST-TB-02', N'May quet the', N'Cong vao', N'Đang hoạt động', 'TEST-CN-02')
    ) AS v(MaTB, LoaiTB, ViTri, TrangThai, MaCN)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.THIETBI t WHERE t.MaTB = v.MaTB);

    INSERT dbo.LICHSU_CONGTAC (MaNV, TuNgay, DenNgay, MaCN)
    SELECT v.MaNV, v.TuNgay, v.DenNgay, v.MaCN
    FROM (VALUES
        ('TEST-NV-01', CAST('2024-01-01' AS DATE), CAST(NULL AS DATE), 'TEST-CN-01'),
        ('TEST-NV-02', CAST('2024-02-01' AS DATE), CAST(NULL AS DATE), 'TEST-CN-01'),
        ('TEST-NV-03', CAST('2024-03-01' AS DATE), CAST(NULL AS DATE), 'TEST-CN-02')
    ) AS v(MaNV, TuNgay, DenNgay, MaCN)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.LICHSU_CONGTAC t
        WHERE t.MaNV = v.MaNV AND t.TuNgay = v.TuNgay
    );

    INSERT dbo.LICHSU_LUONG (MaNV, NgayHieuLuc, LuongCoBan, MucHoaHongBuoi)
    SELECT v.MaNV, v.NgayHieuLuc, v.LuongCoBan, v.MucHoaHongBuoi
    FROM (VALUES
        ('TEST-NV-01', CAST('2024-01-01' AS DATE), CAST(18000000 AS DECIMAL(18,2)), CAST(0 AS DECIMAL(18,2))),
        ('TEST-NV-02', CAST('2024-02-01' AS DATE), CAST(12000000 AS DECIMAL(18,2)), CAST(150000 AS DECIMAL(18,2))),
        ('TEST-NV-03', CAST('2024-03-01' AS DATE), CAST(9000000 AS DECIMAL(18,2)), CAST(0 AS DECIMAL(18,2)))
    ) AS v(MaNV, NgayHieuLuc, LuongCoBan, MucHoaHongBuoi)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.LICHSU_LUONG t
        WHERE t.MaNV = v.MaNV AND t.NgayHieuLuc = v.NgayHieuLuc
    );

    INSERT dbo.LOYALTY (MaHV, DiemThuong, TongChiTieu12T, NgayCapNhat, MaHang)
    SELECT v.MaHV, v.DiemThuong, v.TongChiTieu12T, v.NgayCapNhat, v.MaHang
    FROM (VALUES
        ('TEST-HV-01', 350, CAST(3500000 AS DECIMAL(18,2)), CAST('2025-02-01T10:00:00' AS DATETIME2(0)), 'TEST-HANG-01'),
        ('TEST-HV-02', 900, CAST(8500000 AS DECIMAL(18,2)), CAST('2025-02-01T10:00:00' AS DATETIME2(0)), 'TEST-HANG-02'),
        ('TEST-HV-03', 0, CAST(0 AS DECIMAL(18,2)), CAST('2025-02-01T10:00:00' AS DATETIME2(0)), NULL)
    ) AS v(MaHV, DiemThuong, TongChiTieu12T, NgayCapNhat, MaHang)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.LOYALTY t WHERE t.MaHV = v.MaHV);

    INSERT dbo.CHITIEU_KY (MaHV, Ky, SoTien)
    SELECT v.MaHV, v.Ky, v.SoTien
    FROM (VALUES
        ('TEST-HV-01', CAST('2025-01-01' AS DATE), CAST(3500000 AS DECIMAL(18,2))),
        ('TEST-HV-02', CAST('2025-01-01' AS DATE), CAST(8500000 AS DECIMAL(18,2)))
    ) AS v(MaHV, Ky, SoTien)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.CHITIEU_KY t WHERE t.MaHV = v.MaHV AND t.Ky = v.Ky
    );

    INSERT dbo.LICHSU_HANG (MaHV, ThoiDiem, HangCu, HangMoi)
    SELECT v.MaHV, v.ThoiDiem, v.HangCu, v.HangMoi
    FROM (VALUES
        ('TEST-HV-01', CAST('2025-01-10T09:00:00' AS DATETIME2(0)), CAST(NULL AS VARCHAR(20)), 'TEST-HANG-01'),
        ('TEST-HV-02', CAST('2025-01-12T09:00:00' AS DATETIME2(0)), CAST(NULL AS VARCHAR(20)), 'TEST-HANG-02')
    ) AS v(MaHV, ThoiDiem, HangCu, HangMoi)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.LICHSU_HANG t
        WHERE t.MaHV = v.MaHV AND t.ThoiDiem = v.ThoiDiem
    );

    /* 3. Hoa don va cac dong hoa don */
    INSERT dbo.HOADON (MaHD, NgayLap, GiamGia, TongTien, TrangThai, MaHV, MaNV)
    SELECT v.MaHD, v.NgayLap, v.GiamGia, v.TongTien, v.TrangThai, v.MaHV, v.MaNV
    FROM (VALUES
        ('TEST-HD-01', CAST('2025-01-10' AS DATE), CAST(0 AS DECIMAL(18,2)), CAST(3500000 AS DECIMAL(18,2)), N'Đã thanh toán', 'TEST-HV-01', 'TEST-NV-03'),
        ('TEST-HD-02', CAST('2025-01-12' AS DATE), CAST(0 AS DECIMAL(18,2)), CAST(60000 AS DECIMAL(18,2)), N'Đã thanh toán', 'TEST-HV-02', 'TEST-NV-03'),
        ('TEST-HD-03', CAST('2025-02-01' AS DATE), CAST(0 AS DECIMAL(18,2)), CAST(30000 AS DECIMAL(18,2)), N'Đã hủy', 'TEST-HV-03', 'TEST-NV-03')
    ) AS v(MaHD, NgayLap, GiamGia, TongTien, TrangThai, MaHV, MaNV)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.HOADON t WHERE t.MaHD = v.MaHD);

    INSERT dbo.CT_HOADON (MaHD, STT, SoLuong, DonGia, MaGoi, MaSP)
    SELECT v.MaHD, v.STT, v.SoLuong, v.DonGia, v.MaGoi, v.MaSP
    FROM (VALUES
        ('TEST-HD-01', 1, 1, CAST(3500000 AS DECIMAL(18,2)), 'TEST-GOI-01', CAST(NULL AS VARCHAR(20))),
        ('TEST-HD-02', 1, 2, CAST(15000 AS DECIMAL(18,2)), CAST(NULL AS VARCHAR(20)), 'TEST-SP-01'),
        ('TEST-HD-02', 2, 1, CAST(30000 AS DECIMAL(18,2)), CAST(NULL AS VARCHAR(20)), 'TEST-SP-02'),
        ('TEST-HD-03', 1, 2, CAST(15000 AS DECIMAL(18,2)), CAST(NULL AS VARCHAR(20)), 'TEST-SP-01')
    ) AS v(MaHD, STT, SoLuong, DonGia, MaGoi, MaSP)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.CT_HOADON t WHERE t.MaHD = v.MaHD AND t.STT = v.STT
    );

    INSERT dbo.THANHTOAN (MaTT, HinhThuc, MaGiaoDich, SoTien, ThoiDiem, KetQua, MaHD)
    SELECT v.MaTT, v.HinhThuc, v.MaGiaoDich, v.SoTien, v.ThoiDiem, v.KetQua, v.MaHD
    FROM (VALUES
        ('TEST-TT-01', N'Tiền mặt', NULL, CAST(3500000 AS DECIMAL(18,2)), CAST('2025-01-10T09:30:00' AS DATETIME2(0)), N'Thành công', 'TEST-HD-01'),
        ('TEST-TT-02', N'VNPay', 'TEST-TXN-02', CAST(60000 AS DECIMAL(18,2)), CAST('2025-01-12T10:30:00' AS DATETIME2(0)), N'Thành công', 'TEST-HD-02'),
        ('TEST-TT-03', N'Thẻ', 'TEST-TXN-03', CAST(30000 AS DECIMAL(18,2)), CAST('2025-02-01T11:00:00' AS DATETIME2(0)), N'Thất bại', 'TEST-HD-03')
    ) AS v(MaTT, HinhThuc, MaGiaoDich, SoTien, ThoiDiem, KetQua, MaHD)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.THANHTOAN t WHERE t.MaTT = v.MaTT);

    /* 4. Hoan tien va dang ky goi */
    INSERT dbo.HOANTIEN
        (MaPhieuHoan, ThoiDiemYC, LyDo, SoTienHoan, TrangThaiDuyet,
         ThoiDiemDuyet, MaHD, MaNVThucHien, MaNVPheDuyet)
    SELECT v.MaPhieuHoan, v.ThoiDiemYC, v.LyDo, v.SoTienHoan, v.TrangThaiDuyet,
           v.ThoiDiemDuyet, v.MaHD, v.MaNVThucHien, v.MaNVPheDuyet
    FROM (VALUES
        ('TEST-HT-01', CAST('2025-01-20T10:00:00' AS DATETIME2(0)), N'Hoan mot phan theo yeu cau kiem thu', CAST(500000 AS DECIMAL(18,2)), N'Đã duyệt', CAST('2025-01-21T09:00:00' AS DATETIME2(0)), 'TEST-HD-01', 'TEST-NV-03', 'TEST-NV-01'),
        ('TEST-HT-02', CAST('2025-02-02T10:00:00' AS DATETIME2(0)), N'Phieu dang cho duyet de kiem thu', CAST(10000 AS DECIMAL(18,2)), N'Chờ duyệt', CAST(NULL AS DATETIME2(0)), 'TEST-HD-02', 'TEST-NV-03', CAST(NULL AS VARCHAR(20)))
    ) AS v(MaPhieuHoan, ThoiDiemYC, LyDo, SoTienHoan, TrangThaiDuyet, ThoiDiemDuyet, MaHD, MaNVThucHien, MaNVPheDuyet)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.HOANTIEN t WHERE t.MaPhieuHoan = v.MaPhieuHoan);

    INSERT dbo.CT_HOANTIEN (MaPhieuHoan, STT, SoLuongHoan, SoTienHoan)
    SELECT v.MaPhieuHoan, v.STT, v.SoLuongHoan, v.SoTienHoan
    FROM (VALUES
        ('TEST-HT-01', 1, 1, CAST(500000 AS DECIMAL(18,2))),
        ('TEST-HT-02', 1, 1, CAST(10000 AS DECIMAL(18,2)))
    ) AS v(MaPhieuHoan, STT, SoLuongHoan, SoTienHoan)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.CT_HOANTIEN t
        WHERE t.MaPhieuHoan = v.MaPhieuHoan AND t.STT = v.STT
    );

    INSERT dbo.GOI_DANGKY (MaDK, NgayBatDau, SoBuoiPT, SoBuoiConLai, TrangThai, MaHD, STT)
    SELECT v.MaDK, v.NgayBatDau, v.SoBuoiPT, v.SoBuoiConLai, v.TrangThai, v.MaHD, v.STT
    FROM (VALUES
        ('TEST-DK-01', CAST('2025-01-10' AS DATE), 12, 10, N'Đang hoạt động', 'TEST-HD-01', 1)
    ) AS v(MaDK, NgayBatDau, SoBuoiPT, SoBuoiConLai, TrangThai, MaHD, STT)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.GOI_DANGKY t WHERE t.MaDK = v.MaDK);

    /* 5. Check-in, lich PT va ton kho */
    INSERT dbo.CHECKIN (MaCheckIn, TGVao, TGRa, TuDongDong, MaDK, MaTB)
    SELECT v.MaCheckIn, v.TGVao, v.TGRa, v.TuDongDong, v.MaDK, v.MaTB
    FROM (VALUES
        ('TEST-CI-01', CAST('2025-01-15T08:00:00' AS DATETIME2(0)), CAST('2025-01-15T09:00:00' AS DATETIME2(0)), CAST(0 AS BIT), 'TEST-DK-01', 'TEST-TB-01'),
        ('TEST-CI-02', CAST('2025-01-17T08:05:00' AS DATETIME2(0)), CAST(NULL AS DATETIME2(0)), CAST(1 AS BIT), 'TEST-DK-01', 'TEST-TB-01')
    ) AS v(MaCheckIn, TGVao, TGRa, TuDongDong, MaDK, MaTB)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.CHECKIN t WHERE t.MaCheckIn = v.MaCheckIn);

    INSERT dbo.DIEUCHINH_CHECKIN (MaCheckIn, ThoiDiemDC, LyDoDC, MaNV)
    SELECT v.MaCheckIn, v.ThoiDiemDC, v.LyDoDC, v.MaNV
    FROM (VALUES
        ('TEST-CI-01', CAST('2025-01-15T09:05:00' AS DATETIME2(0)), N'Dieu chinh gio ra kiem thu', 'TEST-NV-03')
    ) AS v(MaCheckIn, ThoiDiemDC, LyDoDC, MaNV)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.DIEUCHINH_CHECKIN t
        WHERE t.MaCheckIn = v.MaCheckIn AND t.ThoiDiemDC = v.ThoiDiemDC
    );

    INSERT dbo.LICHHEN_PT
        (MaLH, TGBatDau, TGKetThuc, TrangThai, LyDoHuy, TGHuy, DiemDanhGia, MaDK, MaCN, MaNV)
    SELECT v.MaLH, v.TGBatDau, v.TGKetThuc, v.TrangThai, v.LyDoHuy, v.TGHuy,
           v.DiemDanhGia, v.MaDK, v.MaCN, v.MaNV
    FROM (VALUES
        ('TEST-LH-01', CAST('2025-01-15T08:00:00' AS DATETIME2(0)), CAST('2025-01-15T09:00:00' AS DATETIME2(0)), N'Hoàn thành', CAST(NULL AS NVARCHAR(500)), CAST(NULL AS DATETIME2(0)), CAST(5 AS TINYINT), 'TEST-DK-01', 'TEST-CN-01', 'TEST-NV-02'),
        ('TEST-LH-02', CAST('2025-01-18T08:00:00' AS DATETIME2(0)), CAST('2025-01-18T09:00:00' AS DATETIME2(0)), N'Đã hủy', N'Hoi vien doi lich', CAST('2025-01-17T15:00:00' AS DATETIME2(0)), CAST(NULL AS TINYINT), 'TEST-DK-01', 'TEST-CN-01', 'TEST-NV-02'),
        ('TEST-LH-03', CAST('2025-01-20T08:00:00' AS DATETIME2(0)), CAST('2025-01-20T09:00:00' AS DATETIME2(0)), N'Đã đặt', CAST(NULL AS NVARCHAR(500)), CAST(NULL AS DATETIME2(0)), CAST(NULL AS TINYINT), 'TEST-DK-01', 'TEST-CN-01', 'TEST-NV-02')
    ) AS v(MaLH, TGBatDau, TGKetThuc, TrangThai, LyDoHuy, TGHuy, DiemDanhGia, MaDK, MaCN, MaNV)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.LICHHEN_PT t WHERE t.MaLH = v.MaLH);

    INSERT dbo.TONKHO (MaCN, MaSP, SoLuongTon, NguongToiThieu)
    SELECT v.MaCN, v.MaSP, v.SoLuongTon, v.NguongToiThieu
    FROM (VALUES
        ('TEST-CN-01', 'TEST-SP-01', 98, 20),
        ('TEST-CN-01', 'TEST-SP-02', 39, 10),
        ('TEST-CN-01', 'TEST-SP-03', 25, 5),
        ('TEST-CN-02', 'TEST-SP-01', 80, 20),
        ('TEST-CN-02', 'TEST-SP-02', 30, 10),
        ('TEST-CN-02', 'TEST-SP-03', 15, 5)
    ) AS v(MaCN, MaSP, SoLuongTon, NguongToiThieu)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.TONKHO t WHERE t.MaCN = v.MaCN AND t.MaSP = v.MaSP
    );

    INSERT dbo.NHATKY_TONKHO
        (MaNK, LoaiThayDoi, SLThayDoi, ThoiDiem, LyDo, MaCN, MaSP, MaHD, MaNV)
    SELECT v.MaNK, v.LoaiThayDoi, v.SLThayDoi, v.ThoiDiem, v.LyDo,
           v.MaCN, v.MaSP, v.MaHD, v.MaNV
    FROM (VALUES
        ('TEST-NK-01', N'Nhập kho', 100, CAST('2025-01-05T09:00:00' AS DATETIME2(0)), N'Nhap hang mau', 'TEST-CN-01', 'TEST-SP-01', CAST(NULL AS VARCHAR(20)), 'TEST-NV-01'),
        ('TEST-NK-02', N'Xuất kho', -2, CAST('2025-01-12T10:00:00' AS DATETIME2(0)), N'Ban hang theo hoa don mau', 'TEST-CN-01', 'TEST-SP-01', 'TEST-HD-02', 'TEST-NV-03'),
        ('TEST-NK-03', N'Nhập kho', 40, CAST('2025-01-05T09:30:00' AS DATETIME2(0)), N'Nhap hang mau', 'TEST-CN-01', 'TEST-SP-02', CAST(NULL AS VARCHAR(20)), 'TEST-NV-01'),
        ('TEST-NK-04', N'Xuất kho', -1, CAST('2025-01-12T10:00:00' AS DATETIME2(0)), N'Ban hang theo hoa don mau', 'TEST-CN-01', 'TEST-SP-02', 'TEST-HD-02', 'TEST-NV-03')
    ) AS v(MaNK, LoaiThayDoi, SLThayDoi, ThoiDiem, LyDo, MaCN, MaSP, MaHD, MaNV)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.NHATKY_TONKHO t WHERE t.MaNK = v.MaNK);

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;

/* Ket qua tong hop cua cac ma seed */
SELECT N'CHINHANH' AS TenBang, COUNT(*) AS SoDong FROM dbo.CHINHANH WHERE MaCN LIKE 'TEST-%'
UNION ALL SELECT N'HOIVIEN', COUNT(*) FROM dbo.HOIVIEN WHERE MaHV LIKE 'TEST-%'
UNION ALL SELECT N'NHANVIEN', COUNT(*) FROM dbo.NHANVIEN WHERE MaNV LIKE 'TEST-%'
UNION ALL SELECT N'HOADON', COUNT(*) FROM dbo.HOADON WHERE MaHD LIKE 'TEST-%'
UNION ALL SELECT N'GOI_DANGKY', COUNT(*) FROM dbo.GOI_DANGKY WHERE MaDK LIKE 'TEST-%'
UNION ALL SELECT N'CHECKIN', COUNT(*) FROM dbo.CHECKIN WHERE MaCheckIn LIKE 'TEST-%'
UNION ALL SELECT N'LICHHEN_PT', COUNT(*) FROM dbo.LICHHEN_PT WHERE MaLH LIKE 'TEST-%'
UNION ALL SELECT N'TONKHO', COUNT(*) FROM dbo.TONKHO WHERE MaCN LIKE 'TEST-%';