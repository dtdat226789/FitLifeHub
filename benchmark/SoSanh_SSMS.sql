/* =====================================================================
   So sánh TRƯỚC / SAU trong SSMS để CHỤP MINH CHỨNG cho báo cáo.
   Cách dùng: mở file trong SSMS, bấm Ctrl+M (Include Actual Execution Plan), bôi đen TỪNG KHỐI rồi F5.
   Xem tab Messages (logical reads, CPU time, elapsed time) và tab Execution plan (Index Seek / Scan,
   số partition được đọc: "Actual Partition Count").
   Thao tác ghi chạy trong BEGIN TRAN ... ROLLBACK nên dữ liệu không đổi.
   Cần chạy 04_du_lieu_demo.sql trên cả hai CSDL trước (khối 1 dùng hội viên demo còn hạn gói).
   Các báo cáo (khối 2, 3, 5) lấy mốc theo NGÀY CHỐT của dữ liệu sinh (31/12/2025), không theo ngày hiện tại,
   vì dữ liệu sinh dừng ở ngày đó.
   ===================================================================== */
SET NOCOUNT ON;
SET STATISTICS IO, TIME ON;
GO

/* ---------- Khối 1 - VẤN ĐỀ 1: check-in (xác thực gói + ghi lượt) ---------- */
DECLARE @MaHV VARCHAR(20), @MaTB VARCHAR(20), @Luc DATETIME2(0) = DATEADD(MINUTE, 18 * 60 + 30, CAST(CAST(GETDATE() AS DATE) AS DATETIME2(0)));
DECLARE @mau TABLE (MaHV VARCHAR(20), HoTen NVARCHAR(100), NhomDV NVARCHAR(50), NgayHetHan DATE, CNMua VARCHAR(20), MaTBGoiY VARCHAR(20));
INSERT @mau EXEC FitLifeHub.dbo.sp_Demo_HoiVienMau @Top = 1;
SELECT @MaHV = MaHV, @MaTB = MaTBGoiY FROM @mau;
PRINT N'===== TRƯỚC: FitLifeHub_Original ====='; 
BEGIN TRAN; EXEC FitLifeHub_Original.dbo.sp_CheckIn @MaHV = @MaHV, @MaTB = @MaTB, @ThoiDiem = @Luc; ROLLBACK;
PRINT N'===== SAU: FitLifeHub =====';
BEGIN TRAN; EXEC FitLifeHub.dbo.sp_CheckIn @MaHV = @MaHV, @MaTB = @MaTB, @ThoiDiem = @Luc; ROLLBACK;
GO

/* ---------- Khối 2 - VẤN ĐỀ 3: báo cáo doanh thu 12 tháng theo tháng ---------- */
DECLARE @Den DATE = '2025-12-31', @Tu DATE = '2025-01-01';   -- 12 tháng cuối của dữ liệu
PRINT N'===== TRƯỚC: FitLifeHub_Original =====';
EXEC FitLifeHub_Original.dbo.sp_BaoCao_DoanhThu @TuNgay = @Tu, @DenNgay = @Den, @KieuNhom = 'THANG';
PRINT N'===== SAU: FitLifeHub =====';
EXEC FitLifeHub.dbo.sp_BaoCao_DoanhThu @TuNgay = @Tu, @DenNgay = @Den, @KieuNhom = 'THANG';
GO

/* ---------- Khối 3 - VẤN ĐỀ 3: tỷ lệ lấp đầy theo giờ (chi nhánh đầu tiên, 7 ngày trước) ---------- */
DECLARE @CN VARCHAR(20) = (SELECT MIN(MaCN) FROM FitLifeHub.dbo.CHINHANH), @Ngay DATE = '2025-12-24';   -- 7 ngày trước ngày chốt
PRINT N'===== TRƯỚC: FitLifeHub_Original =====';
EXEC FitLifeHub_Original.dbo.sp_BaoCao_LapDayTheoGio @MaCN = @CN, @Ngay = @Ngay;
PRINT N'===== SAU: FitLifeHub =====';
EXEC FitLifeHub.dbo.sp_BaoCao_LapDayTheoGio @MaCN = @CN, @Ngay = @Ngay;
-- Partition: số dòng từng phân vùng của CHECKIN (chỉ 1 dòng nếu CHECKIN chưa được partition)
SELECT PartitionSo = p.partition_number, SoDong = p.rows
FROM FitLifeHub.sys.partitions p
WHERE p.object_id = OBJECT_ID(N'FitLifeHub.dbo.CHECKIN') AND p.index_id IN (0, 1) AND p.rows > 0
ORDER BY p.partition_number;
GO

/* ---------- Khối 4 - VẤN ĐỀ 4: thanh toán + tích điểm + xét hạng ---------- */
-- Kiểu bảng (TVP) không dùng được xuyên CSDL nên khối này chạy riêng trong từng CSDL:
USE FitLifeHub_Original;
GO
DECLARE @HV VARCHAR(20) = (SELECT TOP (1) MaHV FROM dbo.HOADON WHERE MaHV LIKE '%-HV-%' GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV);
DECLARE @NV VARCHAR(20) = (SELECT TOP (1) nv.MaNV FROM dbo.NHANVIEN nv JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL WHERE nv.ChucVu = N'Lễ tân' ORDER BY nv.MaNV);
DECLARE @ct dbo.tt_ChiTietHoaDon; INSERT @ct (MaGoi, MaSP, SoLuong) SELECT TOP (1) MaGoi, NULL, 1 FROM dbo.GOIDICHVU WHERE SoBuoiPT = 0 ORDER BY GiaTien DESC;
DECLARE @hd TABLE (MaHD VARCHAR(20), MaCN VARCHAR(20), TamTinh DECIMAL(18,2), GiamGia DECIMAL(18,2), TongTien DECIMAL(18,2));
PRINT N'===== TRƯỚC: FitLifeHub_Original (chỉ xem số liệu của sp_ThanhToanHoaDon) =====';
BEGIN TRAN;
    SET STATISTICS IO, TIME OFF;
    INSERT @hd EXEC dbo.sp_HoaDon_Tao @MaNV = @NV, @MaHV = @HV, @GiamGia = 0, @ChiTiet = @ct;
    DECLARE @MaHD VARCHAR(20) = (SELECT MaHD FROM @hd);
    SET STATISTICS IO, TIME ON;
    EXEC dbo.sp_ThanhToanHoaDon @MaHD = @MaHD, @HinhThuc = N'Tiền mặt';
ROLLBACK;
GO
USE FitLifeHub;
GO
DECLARE @HV VARCHAR(20) = (SELECT TOP (1) MaHV FROM dbo.HOADON WHERE MaHV LIKE '%-HV-%' GROUP BY MaHV ORDER BY COUNT(*) DESC, MaHV);
DECLARE @NV VARCHAR(20) = (SELECT TOP (1) nv.MaNV FROM dbo.NHANVIEN nv JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL WHERE nv.ChucVu = N'Lễ tân' ORDER BY nv.MaNV);
DECLARE @ct dbo.tt_ChiTietHoaDon; INSERT @ct (MaGoi, MaSP, SoLuong) SELECT TOP (1) MaGoi, NULL, 1 FROM dbo.GOIDICHVU WHERE SoBuoiPT = 0 ORDER BY GiaTien DESC;
DECLARE @hd TABLE (MaHD VARCHAR(20), MaCN VARCHAR(20), TamTinh DECIMAL(18,2), GiamGia DECIMAL(18,2), TongTien DECIMAL(18,2));
PRINT N'===== SAU: FitLifeHub (chỉ xem số liệu của sp_ThanhToanHoaDon) =====';
BEGIN TRAN;
    SET STATISTICS IO, TIME OFF;
    INSERT @hd EXEC dbo.sp_HoaDon_Tao @MaNV = @NV, @MaHV = @HV, @GiamGia = 0, @ChiTiet = @ct;
    DECLARE @MaHD VARCHAR(20) = (SELECT MaHD FROM @hd);
    SET STATISTICS IO, TIME ON;
    EXEC dbo.sp_ThanhToanHoaDon @MaHD = @MaHD, @HinhThuc = N'Tiền mặt';
ROLLBACK;
GO

/* ---------- Khối 5 - VẤN ĐỀ 5: hoa hồng tháng trước (HLV điều chuyển có 2 dòng ở bản SAU) ---------- */
DECLARE @T DATE = '2025-12-15';   -- tháng 12/2025 (tháng cuối của dữ liệu sinh)
DECLARE @Nam INT = YEAR(@T), @Thang INT = MONTH(@T);
PRINT N'===== TRƯỚC: FitLifeHub_Original (gán theo chi nhánh HIỆN TẠI) =====';
EXEC FitLifeHub_Original.dbo.sp_TinhHoaHong @Nam = @Nam, @Thang = @Thang;
PRINT N'===== SAU: FitLifeHub (theo chi nhánh TẠI NGÀY DẠY) =====';
EXEC FitLifeHub.dbo.sp_TinhHoaHong @Nam = @Nam, @Thang = @Thang;
-- Lịch sử công tác của các HLV điều chuyển trong tháng đó
SELECT ls.*, nv.HoTen FROM FitLifeHub.dbo.LICHSU_CONGTAC ls JOIN FitLifeHub.dbo.NHANVIEN nv ON nv.MaNV = ls.MaNV
WHERE ls.MaNV IN (SELECT MaNV FROM FitLifeHub.dbo.LICHSU_CONGTAC WHERE DenNgay >= DATEFROMPARTS(YEAR(@T), MONTH(@T), 1)
                  AND DenNgay < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@T), MONTH(@T), 1)))
ORDER BY ls.MaNV, ls.TuNgay;
GO

/* ---------- Khối 6 - VẤN ĐỀ 2: chốt chặn trùng lịch ở mức dữ liệu (chỉ FitLifeHub) ----------
   Thử chèn thẳng 1 lịch CÙNG giờ bắt đầu với lịch đã có của HLV (chạy trong BEGIN TRAN ... ROLLBACK).
   - Nếu CSDL có chỉ mục UNIQUE theo (MaNV, TGBatDau): trả lỗi 2601/2627.
   - Nếu không có: hiển thị "chèn thành công (đã ROLLBACK)", tức chưa có chốt chặn ở mức dữ liệu.
   Chỉ mục UNIQUE không chặn được lịch GIAO NHAU nhưng khác giờ bắt đầu; phần đó do khóa trong sp_DatLichPT
   (bản tối ưu) hoặc trigger đảm nhiệm, không phải do tập chỉ mục của nhóm.
   (Demo đồng thời 20 yêu cầu: dùng trang "Demo hiệu năng" của app hoặc benchmark/DoHieuNang.py) */
USE FitLifeHub;
GO
DECLARE @nv VARCHAR(20), @cn VARCHAR(20), @dk VARCHAR(20), @bd DATETIME2(0);
SELECT TOP (1) @nv = MaNV, @cn = MaCN, @dk = MaDK, @bd = TGBatDau FROM dbo.LICHHEN_PT WHERE TrangThai = N'Đã đặt' ORDER BY TGBatDau;
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.LICHHEN_PT (MaLH, TGBatDau, TGKetThuc, TrangThai, LyDoHuy, TGHuy, DiemDanhGia, MaDK, MaCN, MaNV)
    VALUES ('THU-TRUNG', @bd, DATEADD(HOUR, 1, @bd), N'Đã đặt', NULL, NULL, NULL, @dk, @cn, @nv);
    ROLLBACK;
    SELECT LoiSo = CAST(NULL AS INT), ThongBao = N'Chèn thành công (đã ROLLBACK): chưa có chốt chặn trùng giờ bắt đầu ở mức dữ liệu';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    SELECT LoiSo = ERROR_NUMBER(), ThongBao = ERROR_MESSAGE();
END CATCH
GO
SET STATISTICS IO, TIME OFF;
GO