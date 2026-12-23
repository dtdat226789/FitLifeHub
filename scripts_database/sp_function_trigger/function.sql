/* =====================================================================
   FitLife Hub - Giai đoạn 2 - THIẾT KẾ VẬT LÝ (chỉ CSDL FitLifeHub)
   File 6_Function.sql: hàm dùng chung cho trigger, procedure và báo cáo.
   Dùng inline table-valued function (iTVF) thay cho scalar function để optimizer
   "nhúng" thẳng vào kế hoạch thực thi (không chạy từng dòng).
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE [FitLifeHub];
GO

-- Vấn đề 5: nhân viên thuộc chi nhánh nào TẠI một ngày (giai đoạn [TuNgay, DenNgay) của LICHSU_CONGTAC)
CREATE OR ALTER FUNCTION dbo.fn_ChiNhanhCuaNV (@MaNV VARCHAR(20), @Ngay DATE)
RETURNS TABLE AS RETURN
    SELECT TOP (1) l.MaCN
    FROM dbo.LICHSU_CONGTAC l
    WHERE l.MaNV = @MaNV AND l.TuNgay <= @Ngay AND (l.DenNgay IS NULL OR @Ngay < l.DenNgay)
    ORDER BY l.TuNgay DESC;
GO

-- Vấn đề 5: mức hoa hồng/buổi có hiệu lực tại một ngày (LICHSU_LUONG)
CREATE OR ALTER FUNCTION dbo.fn_MucHoaHong (@MaNV VARCHAR(20), @Ngay DATE)
RETURNS TABLE AS RETURN
    SELECT TOP (1) l.MucHoaHongBuoi, l.LuongCoBan
    FROM dbo.LICHSU_LUONG l
    WHERE l.MaNV = @MaNV AND l.NgayHieuLuc <= @Ngay
    ORDER BY l.NgayHieuLuc DESC;
GO

-- Vấn đề 4: hạng tương ứng với tổng chi tiêu 12 tháng
CREATE OR ALTER FUNCTION dbo.fn_HangTheoChiTieu (@TongChiTieu DECIMAL(18,2))
RETURNS TABLE AS RETURN
    SELECT TOP (1) h.MaHang, h.TenHang
    FROM dbo.HANG h
    WHERE h.NguongDuoi <= @TongChiTieu
    ORDER BY h.NguongDuoi DESC;
GO

-- Vấn đề 4: điểm thưởng của một khoản thanh toán (1 điểm = 100.000 đ). Scalar UDF đơn giản, SQL Server 2019+ tự inline.
CREATE OR ALTER FUNCTION dbo.fn_DiemThuong (@SoTien DECIMAL(18,2))
RETURNS INT WITH SCHEMABINDING AS
BEGIN
    RETURN CAST(FLOOR(ISNULL(@SoTien, 0) / 100000) AS INT);
END
GO

-- Vấn đề 1: các gói (GOIDICHVU.ThoiHan tính theo THÁNG: 3, 6, 12) của hội viên còn hiệu lực tại một ngày, kèm ngày hết hạn suy ra và dịch vụ
CREATE OR ALTER FUNCTION dbo.fn_GoiHieuLuc (@MaHV VARCHAR(20), @Ngay DATE)
RETURNS TABLE AS RETURN
    SELECT g.MaDK, g.NgayBatDau, NgayHetHan = DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau), gd.MaDV, gd.MaGoi,
           g.SoBuoiPT, g.SoBuoiConLai
    FROM dbo.HOADON hd
    JOIN dbo.GOI_DANGKY g ON g.MaHD = hd.MaHD
    JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
    JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
    WHERE hd.MaHV = @MaHV AND g.TrangThai = N'Đang hoạt động'
      AND g.NgayBatDau <= @Ngay AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) > @Ngay;
GO
PRINT N'Đã tạo function cho FitLifeHub.';
GO