/* =====================================================================
   FitLife Hub - Dữ liệu bổ sung để DEMO ứng dụng (chạy trên cả hai CSDL, sau 01 và 02).
   Dữ liệu sinh bởi script của nhóm kết thúc năm 2025-đầu 2026 nên gần như không còn
   gói nào còn hạn và không có HLV nào từng điều chuyển. Script này:
     1. Tạo 40 hội viên demo (CCCD 0990000000xx) và bán cho mỗi người 1 gói tập + 1 gói có buổi PT,
        đi qua đúng sp_HoaDon_Tao + sp_ThanhToanHoaDon của ứng dụng.
     2. Điều chuyển 3 HLV sang chi nhánh kế tiếp từ ngày 15/03/2026 để minh họa vấn đề 5
        (chỉ khi dữ liệu chưa có HLV nào điều chuyển, tức dữ liệu sinh bằng script bản 1).
   Chạy lại nhiều lần được: hội viên/điều chuyển đã có sẽ được bỏ qua.
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET XACT_ABORT ON;
GO

DECLARE @GoiTap VARCHAR(20), @GoiPT VARCHAR(20);
-- Gói tập: không kèm buổi PT, thời hạn >= 3 tháng, rẻ nhất
SELECT TOP (1) @GoiTap = g.MaGoi FROM dbo.GOIDICHVU g JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
WHERE g.TrangThai IN (N'Đang bán', N'Dang ban') AND g.SoBuoiPT = 0 AND g.ThoiHan >= 3 AND dv.NhomDV NOT IN (N'PT')
ORDER BY g.GiaTien, g.MaGoi;
-- Gói PT: ưu tiên dịch vụ nhóm PT, có >= 8 buổi, thời hạn >= 3 tháng
SELECT TOP (1) @GoiPT = g.MaGoi FROM dbo.GOIDICHVU g JOIN dbo.DICHVU dv ON dv.MaDV = g.MaDV
WHERE g.TrangThai IN (N'Đang bán', N'Dang ban') AND g.SoBuoiPT >= 8 AND g.ThoiHan >= 3
ORDER BY CASE WHEN dv.NhomDV = N'PT' THEN 0 ELSE 1 END, g.GiaTien, g.MaGoi;
IF @GoiTap IS NULL OR @GoiPT IS NULL
    THROW 50690, N'Không tìm thấy gói tập (SoBuoiPT = 0) hoặc gói PT (SoBuoiPT >= 8) đang bán, thời hạn >= 3 tháng.', 1;
PRINT N'Gói tập demo: ' + @GoiTap + N', gói PT demo: ' + @GoiPT;

DECLARE @DsCN TABLE (STT INT IDENTITY, MaCN VARCHAR(20));
INSERT @DsCN(MaCN) SELECT TOP (3) MaCN FROM dbo.CHINHANH ORDER BY MaCN;

DECLARE @i INT = 1, @SoMoi INT = 0;
WHILE @i <= 40
BEGIN
    DECLARE @CCCD CHAR(12) = '0990000000' + RIGHT('0' + CAST(@i AS VARCHAR(2)), 2);
    IF NOT EXISTS (SELECT 1 FROM dbo.HOIVIEN WHERE CCCD = @CCCD)
    BEGIN
        DECLARE @SDT VARCHAR(15) = '09900000' + RIGHT('0' + CAST(@i AS VARCHAR(2)), 2);
        DECLARE @Ten NVARCHAR(100) = N'Hội viên Demo ' + RIGHT('0' + CAST(@i AS VARCHAR(2)), 2);
        DECLARE @Email VARCHAR(100) = 'demo' + RIGHT('0' + CAST(@i AS VARCHAR(2)), 2) + '@fitlife.test';
        DECLARE @NgaySinh DATE = DATEFROMPARTS(1985 + @i % 15, 1 + @i % 12, 1 + @i % 27);
        DECLARE @GioiTinh NVARCHAR(10) = CASE WHEN @i % 2 = 0 THEN N'Nam' ELSE N'Nữ' END;
        DECLARE @Kq TABLE (MaHV VARCHAR(20));
        DELETE @Kq;
        INSERT @Kq EXEC dbo.sp_HoiVien_Them @HoTen = @Ten, @CCCD = @CCCD, @SDT = @SDT, @Email = @Email,
                                            @GioiTinh = @GioiTinh, @NgaySinh = @NgaySinh;
        DECLARE @MaHV VARCHAR(20) = (SELECT MaHV FROM @Kq);

        DECLARE @MaCN VARCHAR(20) = (SELECT MaCN FROM @DsCN WHERE STT = 1 + (@i - 1) % (SELECT COUNT(*) FROM @DsCN));
        DECLARE @MaNV VARCHAR(20);
        SELECT TOP (1) @MaNV = nv.MaNV FROM dbo.NHANVIEN nv JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL
        WHERE ls.MaCN = @MaCN AND NOT EXISTS (SELECT 1 FROM dbo.vw_App_HLV h WHERE h.MaNV = nv.MaNV)
        ORDER BY nv.MaNV;

        DECLARE @CT dbo.tt_ChiTietHoaDon;
        DELETE @CT;
        INSERT @CT(MaGoi, MaSP, SoLuong) VALUES (@GoiTap, NULL, 1), (@GoiPT, NULL, 1);
        DECLARE @HD TABLE (MaHD VARCHAR(20), MaCN VARCHAR(20), TamTinh DECIMAL(18,2), GiamGia DECIMAL(18,2), TongTien DECIMAL(18,2));
        DELETE @HD;
        INSERT @HD EXEC dbo.sp_HoaDon_Tao @MaNV = @MaNV, @MaHV = @MaHV, @GiamGia = 0, @ChiTiet = @CT;
        DECLARE @MaHD VARCHAR(20) = (SELECT MaHD FROM @HD);

        DECLARE @TT TABLE (MaHD VARCHAR(20), TongTien DECIMAL(18,2), DiemCong INT, DiemThuong INT,
                           TongChiTieu12T DECIMAL(18,2), HangCu NVARCHAR(50), HangMoi NVARCHAR(50));
        INSERT @TT EXEC dbo.sp_ThanhToanHoaDon @MaHD = @MaHD, @HinhThuc = N'Tiền mặt', @MaGiaoDich = NULL;
        SET @SoMoi += 1;
    END
    SET @i += 1;
END
PRINT N'Đã tạo ' + CAST(@SoMoi AS NVARCHAR(10)) + N' hội viên demo có gói còn hạn.';
GO

/* Điều chuyển 3 HLV (chưa từng điều chuyển) sang chi nhánh kế tiếp từ 15/03/2026 */
DECLARE @Ngay DATE = '2026-03-15';
DECLARE @HLV TABLE (STT INT IDENTITY, MaNV VARCHAR(20), MaCN VARCHAR(20));
-- Bỏ qua nếu dữ liệu đã có HLV điều chuyển (script sinh dữ liệu bản 2 đã tạo sẵn) để không làm lệch lịch PT đã sinh
IF NOT EXISTS (SELECT 1 FROM dbo.LICHSU_CONGTAC ls JOIN dbo.vw_App_HLV h ON h.MaNV = ls.MaNV WHERE ls.DenNgay IS NOT NULL)
    INSERT @HLV(MaNV, MaCN)
    SELECT TOP (3) ls.MaNV, ls.MaCN
    FROM dbo.LICHSU_CONGTAC ls JOIN dbo.vw_App_HLV h ON h.MaNV = ls.MaNV
    WHERE ls.DenNgay IS NULL AND ls.TuNgay < @Ngay
      AND NOT EXISTS (SELECT 1 FROM dbo.LICHSU_CONGTAC x WHERE x.MaNV = ls.MaNV AND x.TuNgay <> ls.TuNgay)
    ORDER BY ls.MaNV;

DECLARE @k INT = 1, @n INT = (SELECT COUNT(*) FROM @HLV);
WHILE @k <= @n
BEGIN
    DECLARE @NV VARCHAR(20), @Cu VARCHAR(20), @Moi VARCHAR(20);
    SELECT @NV = MaNV, @Cu = MaCN FROM @HLV WHERE STT = @k;
    SELECT TOP (1) @Moi = MaCN FROM dbo.CHINHANH WHERE MaCN > @Cu ORDER BY MaCN;
    IF @Moi IS NULL SELECT TOP (1) @Moi = MaCN FROM dbo.CHINHANH ORDER BY MaCN;
    DECLARE @BiAnhHuong TABLE (MaLH VARCHAR(20), TGBatDau DATETIME2(0), TGKetThuc DATETIME2(0), MaHV VARCHAR(20), HoiVien NVARCHAR(100), MaCN VARCHAR(20));
    INSERT @BiAnhHuong EXEC dbo.sp_NhanSu_DieuChuyen @MaNV = @NV, @MaCNMoi = @Moi, @NgayHieuLuc = @Ngay;
    PRINT N'Điều chuyển HLV ' + @NV + N': ' + @Cu + N' -> ' + @Moi + N' từ 15/03/2026';
    SET @k += 1;
END
GO