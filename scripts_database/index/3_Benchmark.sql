/*
    FitLife Hub - Giai doan 2
    File: 3_Benchmark.sql - do 26 truy van doc (Q01..) va ghi vao dbo.BenchmarkResult.
    LUU Y KHI CHAY TRONG SSMS: cac truy van duoc chay that nen SSMS se nhan hang tram nghin dong ket qua (khoang 220.000 dong
    cho 3 lan chay). Logical reads va CPU khong bi anh huong, nhung ElapsedUs co the bi cong them thoi gian SSMS nhan/ve luoi.
    Truoc khi chay, bat: Query > Query Options > Results > Grid > "Discard results after execution" (hoac Ctrl+Shift+R ... Results to File/Text),
    hoac chay bang sqlcmd co -o NUL. Chi so chinh de bao cao la LogicalReads.
    CACH DUNG (hai CSDL, du lieu giong het nhau):
      1) Mo FitLifeHub_Original (khong index/partition) -> chay toan bo file: @Phase tu dat N'Original'.
      2) Tren FitLifeHub chay 2_Create_Indexes.sql, roi chay file nay: @Phase tu dat N'Index'.
      3) Neu da partition FitLifeHub: doi @Phase = N'IndexPartition' (hoac N'Partition' neu chi partition), chay lai.
      4) Mo 4_Compare_And_Inventory.sql (chay o FitLifeHub; doc ket qua Original qua ten ba phan).
      Moi CSDL giu bang dbo.BenchmarkResult rieng. Neu bang cu co CHECK Phase IN ('Before','After') thi DROP TABLE dbo.BenchmarkResult truoc.
    - Moi truy van chay @SoLan lan; luu logical reads, CPU (ms), thoi gian (micro giay) theo tung lan.
    - Do bang sys.dm_exec_requests nen can quyen VIEW SERVER STATE (hoac dung SET STATISTICS IO, TIME thu cong).
    - Trong SSMS bat Query > Query Options > Results > 'Discard results after execution' de khong tinh thoi gian hien luoi ket qua.
    - Tham so lay tu chinh du lieu (hoi vien/HLV co nhieu dong nhat) nen khong can sua; kieu bien varchar(50) la gia dinh:
      doi cho khop kieu cot that (neu khoa la int thi doi thanh int).
    - Gia tri chuoi trang thai (N'Đang hoạt động', N'Chờ duyệt', N'Đã duyệt', N'Đã thanh toán', NhomDV...) la GIA DINH: thay bang gia tri that.
    - Chi do truy van DOC. Chi phi GHI (INSERT check-in Q02, check-out Q03, dong ban ghi cong tac Q22, xem 3.3_Index_Query_Benchmark.sql)
      do rieng bang SET STATISTICS IO/TIME trong BEGIN TRAN ... ROLLBACK de neu anh huong cua index len thao tac ghi.
    - RunNo = 0 la lan chay khoi dong (lam nong bo nho dem), duoc luu nhung KHONG tinh; file 4 lay TRUNG VI (median), min, max cua RunNo >= 1.
    - Truoc khi do: UPDATE STATISTICS ... WITH FULLSCAN o ca hai CSDL. Moi lan chay xoa ket qua cu cung Phase, nen KHONG chay xen ke hai lan tren cung mot CSDL va cung Phase.
    Luu UTF-8 co BOM. Chua chay tren SQL Server; da kiem tra cu phap bang sqlglot.
*/
-- Chon dung CSDL (chi bat MOT dong):
--USE FitLifeHub_Original;   -- do baseline  (Phase tu dat = Original)
USE FitLifeHub;         -- do ban toi uu (Phase tu dat = Index; doi tay thanh IndexPartition sau khi partition)
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON; -- bat buoc cho chi muc filtered
GO

IF OBJECT_ID(N'dbo.BenchmarkResult') IS NULL
    CREATE TABLE dbo.BenchmarkResult (
        Id           int IDENTITY(1,1) PRIMARY KEY,
        Phase        nvarchar(20) NOT NULL CHECK (Phase IN (N'Original', N'Index', N'Partition', N'IndexPartition')),
        RunNo        int          NOT NULL,
        QueryId      nvarchar(10) NOT NULL,
        LogicalReads bigint       NOT NULL,
        CpuMs        int          NOT NULL,
        ElapsedUs    bigint       NOT NULL,
        RunAt        datetime2(0) NOT NULL DEFAULT SYSDATETIME()
    );
GO

DECLARE @Phase nvarchar(20) = CASE WHEN DB_NAME() = N'FitLifeHub_Original' THEN N'Original' ELSE N'Index' END;
-- SET @Phase = N'IndexPartition';   -- <== bo chu thich dong nay khi do sau khi da partition (o FitLifeHub)
DECLARE @SoLan int = 5;   -- so lan do THAT (RunNo 1..@SoLan); RunNo = 0 la lan chay khoi dong, khong tinh vao ket qua
PRINT N'Dang do tren CSDL ' + DB_NAME() + N' voi Phase = ' + @Phase;

-- ---- Tham so lay tu du lieu that ----
DECLARE @MaDK varchar(50), @MaHD varchar(50), @MaHV varchar(50), @MaTB varchar(50), @MaCN varchar(50), @MaCNCu varchar(50),
        @MaNV varchar(50), @MaSP varchar(50), @Email nvarchar(200);
SELECT TOP (1) @MaDK = MaDK FROM dbo.CHECKIN GROUP BY MaDK ORDER BY COUNT(*) DESC;
SELECT TOP (1) @MaHD = MaHD FROM dbo.GOI_DANGKY WHERE MaDK = @MaDK;
SELECT TOP (1) @MaHV = MaHV FROM dbo.HOADON WHERE MaHD = @MaHD;
SELECT TOP (1) @MaTB = MaTB FROM dbo.CHECKIN WHERE MaDK = @MaDK;
SELECT TOP (1) @MaCN = MaCN FROM dbo.THIETBI WHERE MaTB = @MaTB;
SET @MaCNCu = @MaCN;
SELECT TOP (1) @MaNV = MaNV FROM dbo.LICHHEN_PT GROUP BY MaNV ORDER BY COUNT(*) DESC;
SELECT TOP (1) @MaSP = MaSP FROM dbo.NHATKY_TONKHO GROUP BY MaSP ORDER BY COUNT(*) DESC;
SELECT TOP (1) @Email = Email FROM dbo.HOIVIEN WHERE Email IS NOT NULL;

-- Moc thoi gian bam theo du lieu (de khoang loc khong rong)
DECLARE @Hom date = (SELECT CAST(MAX(NgayLap) AS date) FROM dbo.HOADON);
DECLARE @Now datetime2(0) = DATEADD(HOUR, 18, CAST(@Hom AS datetime2(0)));
DECLARE @Tu datetime2(0) = DATEADD(MONTH, -1, @Now), @Den datetime2(0) = @Now, @T datetime2(0) = @Now;
DECLARE @Bat datetime2(0) = DATEADD(DAY, 1, @Now), @Ket datetime2(0) = DATEADD(MINUTE, 60, DATEADD(DAY, 1, @Now));
DECLARE @NgayHieuLuc date = DATEADD(MONTH, -1, @Hom), @Ngay date = @Hom;
DECLARE @DauThang date = DATEFROMPARTS(YEAR(@Hom), MONTH(@Hom), 1);
DECLARE @DauThangSau date = DATEADD(MONTH, 1, @DauThang);
DECLARE @TuKy date = (SELECT MIN(Ky) FROM dbo.CHITIEU_KY), @DenKy date = DATEADD(MONTH, 3, (SELECT MIN(Ky) FROM dbo.CHITIEU_KY));
DECLARE @MocChuaQuayLai datetime2(0) = DATEADD(DAY, -30, @Now);

DECLARE @r0 bigint, @c0 int, @t0 datetime2(7), @i int = 0;   -- RunNo 0 = lan lam nong (van luu de kiem tra, nhung 4_Compare bo qua)
DELETE FROM dbo.BenchmarkResult WHERE Phase = @Phase;   -- chay lai cung Phase se ghi de ket qua cu

WHILE @i <= @SoLan
BEGIN

    -- Q01 | Xác thực quyền vào cổng (tìm gói hợp lệ của hội viên) | Chuc nang: 1. Xác thực và ghi Check-in | Index: #6, #4, #1
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT TOP (1) g.MaDK
    FROM dbo.HOADON h
    JOIN dbo.CT_HOADON ct   ON ct.MaHD = h.MaHD
    JOIN dbo.GOI_DANGKY g   ON g.MaHD = ct.MaHD AND g.STT = ct.STT
    JOIN dbo.GOIDICHVU gd   ON gd.MaGoi = ct.MaGoi
    JOIN dbo.DICHVU dv      ON dv.MaDV = gd.MaDV
    JOIN dbo.THIETBI tb     ON tb.MaTB = @MaTB
    JOIN dbo.CHINHANH cn    ON cn.MaCN = tb.MaCN
    JOIN dbo.CHINHANH_DICHVU cd ON cd.MaCN = tb.MaCN AND cd.MaDV = gd.MaDV
    WHERE h.MaHV = @MaHV
      AND h.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần')
      AND g.TrangThai = N'Đang hoạt động'
      AND g.NgayBatDau <= CAST(@Now AS date)
      AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) > CAST(@Now AS date)
      AND dv.NhomDV = N'Phòng tập'
      AND CAST(@Now AS time(0)) >= cn.GioMoCua AND CAST(@Now AS time(0)) < cn.GioDongCua
      AND NOT EXISTS (SELECT 1 FROM dbo.CHECKIN c WHERE c.MaDK = g.MaDK AND c.TGRa IS NULL);
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q01', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q04 | Danh sách hội viên check-in theo chi nhánh và khung giờ | Chuc nang: 10. Tra cứu danh sách Check-in theo khung giờ | Index: #2
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT c.MaCheckIn, c.TGVao, c.TGRa, g.MaDK, h.MaHV
    FROM dbo.THIETBI tb
    JOIN dbo.CHECKIN c    ON c.MaTB = tb.MaTB AND c.TGVao >= @Tu AND c.TGVao < @Den
    JOIN dbo.GOI_DANGKY g ON g.MaDK = c.MaDK
    JOIN dbo.HOADON h     ON h.MaHD = g.MaHD
    WHERE tb.MaCN = @MaCN
    ORDER BY c.TGVao;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q04', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q05 | Tỷ lệ lấp đầy tại một thời điểm | Chuc nang: 12. Báo cáo tỷ lệ lấp đầy theo khung giờ | Index: #2
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT cn.MaCN, COUNT(*) AS DangCoMat, cn.SucChua,
           CAST(COUNT(*) AS decimal(9,4)) / cn.SucChua AS TyLeLapDay
    FROM dbo.CHINHANH cn
    JOIN dbo.THIETBI tb ON tb.MaCN = cn.MaCN
    JOIN dbo.CHECKIN c  ON c.MaTB = tb.MaTB
                       AND c.TGVao <= @T AND c.TGVao >= DATEADD(HOUR, -6, @T)
                       AND (c.TGRa IS NULL OR c.TGRa > @T)
    WHERE cn.MaCN = @MaCN
    GROUP BY cn.MaCN, cn.SucChua;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q05', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q06 | Lịch sử check-in của một hội viên | Chuc nang: 8. Tra cứu lịch sử tập luyện/lịch PT | Index: #6, #4, #3
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT c.TGVao, c.TGRa, c.MaTB, g.MaDK
    FROM dbo.HOADON h
    JOIN dbo.GOI_DANGKY g ON g.MaHD = h.MaHD
    JOIN dbo.CHECKIN c    ON c.MaDK = g.MaDK
    WHERE h.MaHV = @MaHV
    ORDER BY c.TGVao DESC;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q06', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q07 | Hội viên lâu chưa quay lại | Chuc nang: 13. Thống kê hội viên sắp hết hạn hoặc lâu chưa quay lại | Index: #5, #6, #3
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT h.MaHV, MAX(c.TGVao) AS LanCuoi
    FROM dbo.GOI_DANGKY g
    JOIN dbo.HOADON h        ON h.MaHD = g.MaHD
    LEFT JOIN dbo.CHECKIN c  ON c.MaDK = g.MaDK
    WHERE g.TrangThai = N'Đang hoạt động' AND h.MaHV IS NOT NULL
    GROUP BY h.MaHV
    HAVING MAX(c.TGVao) IS NULL OR MAX(c.TGVao) < @MocChuaQuayLai;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q07', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q08 | Hội viên có gói sắp hết hạn | Chuc nang: 13. Thống kê hội viên sắp hết hạn hoặc lâu chưa quay lại | Index: #5
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT g.MaDK, h.MaHV, DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) AS NgayHetHan
    FROM dbo.GOI_DANGKY g
    JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
    JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
    JOIN dbo.HOADON h     ON h.MaHD = g.MaHD
    WHERE g.TrangThai = N'Đang hoạt động'
      AND g.NgayBatDau >= DATEADD(MONTH, -12, @Hom)
      AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) >= @Hom
      AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) <  DATEADD(DAY, 7, @Hom);
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q08', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q09 | Hóa đơn của hội viên theo thời gian | Chuc nang: 8. Tra cứu lịch sử (mở rộng: hóa đơn) | Index: #6
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT h.MaHD, h.NgayLap, h.TongTien, h.GiamGia, h.TrangThai
    FROM dbo.HOADON h
    WHERE h.MaHV = @MaHV AND h.NgayLap >= CAST(@Tu AS date) AND h.NgayLap < CAST(@Den AS date)
    ORDER BY h.NgayLap DESC;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q09', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q10 | Doanh thu chi nhánh theo tháng | Chuc nang: 11. Báo cáo doanh thu chi nhánh | Index: #7
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT YEAR(h.NgayLap) AS Nam, MONTH(h.NgayLap) AS Thang, SUM(h.TongTien) AS DoanhThuGop
    FROM dbo.HOADON h
    JOIN dbo.LICHSU_CONGTAC ls
      ON ls.MaNV = h.MaNV AND h.NgayLap >= ls.TuNgay AND (ls.DenNgay IS NULL OR h.NgayLap < ls.DenNgay)
    WHERE ls.MaCN = @MaCN
      AND h.NgayLap >= CAST(@Tu AS date) AND h.NgayLap < CAST(@Den AS date)
      AND h.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')
    GROUP BY YEAR(h.NgayLap), MONTH(h.NgayLap)
    ORDER BY Nam, Thang;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q10', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q11 | Doanh thu toàn hệ thống theo tháng | Chuc nang: 16. Báo cáo toàn hệ thống | Index: #7
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT YEAR(h.NgayLap) AS Nam, MONTH(h.NgayLap) AS Thang, SUM(h.TongTien) AS DoanhThuGop
    FROM dbo.HOADON h
    WHERE h.NgayLap >= CAST(@Tu AS date) AND h.NgayLap < CAST(@Den AS date)
      AND h.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')
    GROUP BY YEAR(h.NgayLap), MONTH(h.NgayLap)
    ORDER BY Nam, Thang;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q11', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q12 | Gói dịch vụ có doanh thu cao nhất trong 6 tháng | Chuc nang: 16. Báo cáo toàn hệ thống | Index: #7
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT TOP (10) ct.MaGoi, SUM(ct.SoLuong * ct.DonGia) AS DoanhThu
    FROM dbo.HOADON h
    JOIN dbo.CT_HOADON ct ON ct.MaHD = h.MaHD
    WHERE h.NgayLap >= DATEADD(MONTH, -6, @Hom)
      AND h.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần')
      AND ct.MaGoi IS NOT NULL
    GROUP BY ct.MaGoi
    ORDER BY DoanhThu DESC;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q12', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q13 | Kiểm tra hóa đơn đã có giao dịch thành công chưa | Chuc nang: 5. Lập hóa đơn và chi tiết | Index: #9
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT 1
    FROM dbo.THANHTOAN
    WHERE MaHD = @MaHD AND KetQua = N'Thành công';
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q13', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q14 | Lịch sử thanh toán của hóa đơn | Chuc nang: 5. Lập hóa đơn và chi tiết (đối soát) | Index: #8
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT ThoiDiem, HinhThuc, SoTien, KetQua
    FROM dbo.THANHTOAN
    WHERE MaHD = @MaHD
    ORDER BY ThoiDiem;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q14', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q15 | Kiểm tra HLV trùng lịch khi đặt (chống Overbooking) | Chuc nang: 3. Đặt lịch PT | Index: #10
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT 1
    FROM dbo.LICHHEN_PT WITH (UPDLOCK, HOLDLOCK)
    WHERE MaNV = @MaNV
      AND TrangThai <> N'Đã hủy'
      AND TGBatDau >= DATEADD(HOUR, -3, @Bat) AND TGBatDau < @Ket
      AND TGKetThuc > @Bat;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q15', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q16 | Đếm số buổi PT đã giữ của gói | Chuc nang: 3. Đặt lịch PT / 4. Hủy-Hoàn thành lịch PT | Index: #11
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT COUNT(*) AS SoBuoiDaGiu
    FROM dbo.LICHHEN_PT
    WHERE MaDK = @MaDK
      AND (TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
           OR (TrangThai = N'Đã hủy' AND DATEDIFF(HOUR, TGHuy, TGBatDau) < 4));
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q16', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q17 | Lịch làm việc của HLV | Chuc nang: 3. Đặt lịch PT | Index: #10
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaLH, TGBatDau, TGKetThuc, TrangThai, MaDK, MaCN
    FROM dbo.LICHHEN_PT
    WHERE MaNV = @MaNV AND TrangThai <> N'Đã hủy'
      AND TGBatDau >= @Tu AND TGBatDau < @Den
    ORDER BY TGBatDau;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q17', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q18 | Lịch hẹn PT của một hội viên | Chuc nang: 8. Tra cứu lịch sử tập luyện/lịch PT | Index: #6, #4, #11
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT l.MaLH, l.TGBatDau, l.TGKetThuc, l.TrangThai, l.DiemDanhGia
    FROM dbo.HOADON h
    JOIN dbo.GOI_DANGKY g ON g.MaHD = h.MaHD
    JOIN dbo.LICHHEN_PT l ON l.MaDK = g.MaDK
    WHERE h.MaHV = @MaHV
    ORDER BY l.TGBatDau DESC;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q18', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q19 | Lịch đã đặt của HLV tại chi nhánh cũ từ ngày điều chuyển | Chuc nang: 17. Điều chuyển nhân sự | Index: #10
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaLH, TGBatDau, TGKetThuc, MaDK
    FROM dbo.LICHHEN_PT
    WHERE MaNV = @MaNV AND MaCN = @MaCNCu
      AND TrangThai <> N'Đã hủy' AND TrangThai = N'Đã đặt'
      AND TGBatDau >= @NgayHieuLuc;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q19', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q20 | Tính hoa hồng PT theo tháng (theo chi nhánh tại thời điểm tập) | Chuc nang: 18. Tính hoa hồng PT | Index: #12
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT l.MaNV, l.MaCN, COUNT(*) AS SoBuoi, SUM(lg.MucHoaHongBuoi) AS HoaHong
    FROM dbo.LICHHEN_PT l
    CROSS APPLY (SELECT TOP (1) s.MucHoaHongBuoi
                 FROM dbo.LICHSU_LUONG s
                 WHERE s.MaNV = l.MaNV AND s.NgayHieuLuc <= CAST(l.TGBatDau AS date)
                 ORDER BY s.NgayHieuLuc DESC) lg
    WHERE l.TrangThai = N'Đã hoàn thành'
      AND l.TGBatDau >= @DauThang AND l.TGBatDau < @DauThangSau
    GROUP BY l.MaNV, l.MaCN;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q20', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q21 | Hiệu suất HLV: số buổi hoàn thành và điểm đánh giá trung bình | Chuc nang: Báo cáo cấp chi nhánh (hiệu suất HLV) | Index: #12
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT l.MaNV, COUNT(*) AS SoBuoiHoanThanh, AVG(CAST(l.DiemDanhGia AS decimal(4,2))) AS DiemTB
    FROM dbo.LICHHEN_PT l
    WHERE l.TrangThai = N'Đã hoàn thành'
      AND l.MaCN = @MaCN
      AND l.TGBatDau >= @Tu AND l.TGBatDau < @Den
    GROUP BY l.MaNV;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q21', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q23 | Nhân viên đang công tác tại một chi nhánh vào một ngày | Chuc nang: 17/18. Điều chuyển; hoa hồng | Index: #14
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaNV, TuNgay, DenNgay
    FROM dbo.LICHSU_CONGTAC
    WHERE MaCN = @MaCN AND TuNgay <= @Ngay
      AND (DenNgay IS NULL OR DenNgay > @Ngay);
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q23', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q24 | Tổng hợp chi tiêu kỳ vừa ra khỏi cửa sổ 12 tháng | Chuc nang: 22. Cập nhật chi tiêu hết hạn 12 tháng | Index: #15
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaHV, SUM(SoTien) AS SoTienHetHan
    FROM dbo.CHITIEU_KY
    WHERE Ky >= @TuKy AND Ky < @DenKy
    GROUP BY MaHV;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q24', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q25 | Lịch sử biến động kho theo chi nhánh và sản phẩm | Chuc nang: 14. Báo cáo tồn kho và sản phẩm bán chạy | Index: #16
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT ThoiDiem, LoaiThayDoi, SLThayDoi, MaHD
    FROM dbo.NHATKY_TONKHO
    WHERE MaCN = @MaCN AND MaSP = @MaSP AND ThoiDiem >= @Tu AND ThoiDiem < @Den
    ORDER BY ThoiDiem;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q25', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q26 | Nhật ký kho của một hóa đơn (hoàn trả hàng) | Chuc nang: 20. Hoàn tiền | Index: #17
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaNK, MaCN, MaSP, LoaiThayDoi, SLThayDoi
    FROM dbo.NHATKY_TONKHO
    WHERE MaHD = @MaHD AND MaHD IS NOT NULL AND LoaiThayDoi = N'Bán';
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q26', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q27 | Danh sách yêu cầu hoàn tiền chờ duyệt | Chuc nang: 20. Hoàn tiền | Index: #18
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT MaPhieuHoan, ThoiDiemYC, MaHD, SoTienHoan
    FROM dbo.HOANTIEN
    WHERE TrangThaiDuyet = N'Chờ duyệt'
    ORDER BY ThoiDiemYC;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q27', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q28 | Tổng tiền đã hoàn của một hóa đơn (kiểm tra RB14) | Chuc nang: 20. Hoàn tiền | Index: #19
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT SUM(SoTienHoan) AS DaHoan
    FROM dbo.HOANTIEN
    WHERE MaHD = @MaHD AND TrangThaiDuyet = N'Đã duyệt';
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q28', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    -- Q29 | Kiểm tra email trùng khi đăng ký hội viên | Chuc nang: 7. Đăng ký hội viên mới | Index: #20
    SELECT @r0 = logical_reads, @c0 = cpu_time, @t0 = SYSDATETIME() FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT 1
    FROM dbo.HOIVIEN
    WHERE Email = @Email AND Email IS NOT NULL;
    INSERT dbo.BenchmarkResult (Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs)
    SELECT @Phase, @i, N'Q29', r.logical_reads - @r0, r.cpu_time - @c0, DATEDIFF(MICROSECOND, @t0, SYSDATETIME())
    FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

    SET @i = @i + 1;
END;

SELECT Phase, COUNT(*) AS SoDongGhi, COUNT(DISTINCT QueryId) AS SoTruyVan FROM dbo.BenchmarkResult GROUP BY Phase;
GO