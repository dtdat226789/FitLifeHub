/* =====================================================================
   5_Write_Cost_Test.sql - Do chi phi THAO TAC GHI cua chi muc
   Cach dung:
     1) Chay file nay tren FitLifeHub_Original (sua dong USE ben duoi).
     2) Chay lai tren FitLifeHub (sau khi cai chi muc).
     3) (Tuy chon) chay lai sau khi phan vung, dat @Phase = N'IndexPartition'.
     4) Chay phan SO SANH o cuoi file.
   Moi lan do: chen @N dong vao bang, do CPU/elapsed/doc-ghi logic/dung luong log,
   roi ROLLBACK -> KHONG lam thay doi du lieu. Run = 0 la lan KHOI DONG (luu nhung khong tinh), Run = 1..@SoLan la
   cac lan do; phan so sanh o cuoi file lay TRUNG VI cua Run >= 1 (giong 3_Benchmark.sql).
   INSERT CHECKIN dung TGVao = hom nay (nhu check-in that), nen khi CHECKIN da partition thi chi ghi vao
   phan vung moi nhat; TGRa giu nguyen khoang thoi gian o lai cua dong goc.
   Luu y: neu da cai trigger tren CHECKIN/THANHTOAN/NHATKY_TONKHO thi trigger cung chay
          (va co the tu choi dong nhan ban); khi do chay o ca hai CSDL de so sanh cong bang.
   ===================================================================== */
USE FitLifeHub_Original;      -- doi thanh USE FitLifeHub; khi do tren CSDL toi uu
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'dbo.WriteCostResult') IS NULL
CREATE TABLE dbo.WriteCostResult (
    Id          int IDENTITY PRIMARY KEY,
    Phase       nvarchar(20)  NOT NULL,
    Test        nvarchar(40)  NOT NULL,
    Run         int           NOT NULL,
    Rows_       int           NOT NULL,
    CpuMs       int           NOT NULL,
    ElapsedMs   int           NOT NULL,
    LogicalReads bigint       NOT NULL,
    Writes      bigint        NOT NULL,
    LogKB       bigint        NULL,
    MeasuredAt  datetime2(0)  NOT NULL DEFAULT SYSDATETIME()
);
GO

DECLARE @Phase nvarchar(20) = CASE WHEN DB_NAME() = N'FitLifeHub_Original' THEN N'Original' ELSE N'Index' END;
-- SET @Phase = N'IndexPartition';   -- bo ghi chu sau khi phan vung
DECLARE @N int = 20000, @SoLan int = 5, @Run int, @T int, @Test nvarchar(40);
DECLARE @Base datetime2(0) = DATEADD(HOUR, 9, CAST(CAST(SYSDATETIME() AS date) AS datetime2(0)));   -- moc TGVao cua dong thu nghiem
DECLARE @cpu0 int, @el0 int, @rd0 bigint, @wr0 bigint, @log bigint;
DECLARE @Tmp TABLE (Test nvarchar(40), Run int, Rows_ int, CpuMs int, ElapsedMs int, LogicalReads bigint, Writes bigint, LogKB bigint); -- bien bang KHONG bi ROLLBACK

PRINT N'Do ghi tren CSDL ' + DB_NAME() + N' voi Phase = ' + @Phase;
DELETE dbo.WriteCostResult WHERE Phase = @Phase;   -- do lai thi xoa ket qua cu cung Phase

SET @T = 1;
WHILE @T <= 3
BEGIN
    SET @Test = CASE @T WHEN 1 THEN N'INSERT CHECKIN'
                        WHEN 2 THEN N'INSERT THANHTOAN'
                        ELSE        N'INSERT NHATKY_TONKHO' END;
    SET @Run = 0;   -- Run 0 = khoi dong (khong tinh khi so sanh)
    WHILE @Run <= @SoLan
    BEGIN
        CHECKPOINT;
        BEGIN TRAN;

        SELECT @cpu0 = cpu_time, @el0 = total_elapsed_time, @rd0 = logical_reads, @wr0 = writes
        FROM sys.dm_exec_requests WHERE session_id = @@SPID;

        IF @T = 1
            -- chi sao chep check-in da dong (TGRa NOT NULL) de khong vi pham chi muc UNIQUE loc "check-in dang mo"
            INSERT dbo.CHECKIN (MaCheckIn, TGVao, TGRa, TuDongDong, MaDK, MaTB)
            SELECT N'WCT-CI-' + RIGHT(N'000000000000' + CAST(s.rn AS nvarchar(12)), 12),
                   DATEADD(SECOND, s.rn, @Base),
                   DATEADD(SECOND, s.rn + DATEDIFF(SECOND, s.TGVao, s.TGRa), @Base),
                   s.TuDongDong, s.MaDK, s.MaTB
            FROM (SELECT TOP (@N) rn = ROW_NUMBER() OVER (ORDER BY MaCheckIn), TGVao, TGRa, TuDongDong, MaDK, MaTB
                  FROM dbo.CHECKIN WHERE TGRa IS NOT NULL ORDER BY MaCheckIn) s;
        ELSE IF @T = 2
            -- chi sao chep giao dich that bai de khong vi pham UX_THANHTOAN_MaHD_ThanhCong
            INSERT dbo.THANHTOAN (MaTT, HinhThuc, MaGiaoDich, SoTien, ThoiDiem, KetQua, MaHD)
            SELECT TOP (@N) N'WCT-TT-' + RIGHT(N'000000000000' + CAST(ROW_NUMBER() OVER (ORDER BY MaTT) AS nvarchar(12)), 12),
                   HinhThuc, N'WCT-TXN-' + RIGHT(N'000000000000' + CAST(ROW_NUMBER() OVER (ORDER BY MaTT) AS nvarchar(12)), 12),
                   SoTien, ThoiDiem, KetQua, MaHD
            FROM dbo.THANHTOAN WHERE KetQua = N'Thất bại' ORDER BY MaTT;
        ELSE
            INSERT dbo.NHATKY_TONKHO (MaNK, LoaiThayDoi, SLThayDoi, ThoiDiem, LyDo, MaCN, MaSP, MaHD, MaNV)
            SELECT TOP (@N) N'WCT-NK-' + RIGHT(N'000000000000' + CAST(ROW_NUMBER() OVER (ORDER BY MaNK) AS nvarchar(12)), 12),
                   LoaiThayDoi, SLThayDoi, ThoiDiem, LyDo, MaCN, MaSP, MaHD, MaNV
            FROM dbo.NHATKY_TONKHO ORDER BY MaNK;

        DECLARE @rows int = @@ROWCOUNT;

        SELECT @log = dt.database_transaction_log_bytes_used / 1024
        FROM sys.dm_tran_database_transactions dt
        JOIN sys.dm_tran_current_transaction ct ON ct.transaction_id = dt.transaction_id
        WHERE dt.database_id = DB_ID();

        INSERT @Tmp (Test, Run, Rows_, CpuMs, ElapsedMs, LogicalReads, Writes, LogKB)
        SELECT @Test, @Run, @rows,
               r.cpu_time - @cpu0, r.total_elapsed_time - @el0, r.logical_reads - @rd0, r.writes - @wr0, @log
        FROM sys.dm_exec_requests r WHERE r.session_id = @@SPID;

        ROLLBACK;   -- khong giu du lieu thu nghiem
        SET @Run += 1;
    END
    SET @T += 1;
END

-- Ghi ket qua sau khi da ROLLBACK (neu ghi trong giao dich thi se bi huy)
INSERT dbo.WriteCostResult (Phase, Test, Run, Rows_, CpuMs, ElapsedMs, LogicalReads, Writes, LogKB)
SELECT @Phase, Test, Run, Rows_, CpuMs, ElapsedMs, LogicalReads, Writes, LogKB FROM @Tmp;
GO

-- Kiem tra khong con dong thu nghiem
SELECT (SELECT COUNT(*) FROM dbo.CHECKIN WHERE MaCheckIn LIKE N'WCT-%')     AS ConLaiCheckin,
       (SELECT COUNT(*) FROM dbo.THANHTOAN WHERE MaTT LIKE N'WCT-%')        AS ConLaiThanhToan,
       (SELECT COUNT(*) FROM dbo.NHATKY_TONKHO WHERE MaNK LIKE N'WCT-%')    AS ConLaiNhatKy;

SELECT Phase, Test, Run, Rows_, CpuMs, ElapsedMs, LogicalReads, Writes, LogKB
FROM dbo.WriteCostResult ORDER BY Phase, Test, Run;
GO

/* ---------------- SO SANH (chay tren FitLifeHub sau khi da do ca hai CSDL) ----------------
   Trung vi cua Run 1..5 (bo Run 0 khoi dong). Doi N'Index' thanh N'IndexPartition' neu so sanh giai doan khac.
;WITH m AS (
    SELECT DISTINCT Phase, Test,
           Cpu   = PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CpuMs)        OVER (PARTITION BY Phase, Test),
           Ms    = PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ElapsedMs)    OVER (PARTITION BY Phase, Test),
           Reads = PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogicalReads) OVER (PARTITION BY Phase, Test),
           Wr    = PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY Writes)       OVER (PARTITION BY Phase, Test),
           LogKB = PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogKB)        OVER (PARTITION BY Phase, Test)
    FROM FitLifeHub_Original.dbo.WriteCostResult WHERE Run >= 1
    UNION ALL
    SELECT DISTINCT Phase, Test,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CpuMs)        OVER (PARTITION BY Phase, Test),
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ElapsedMs)    OVER (PARTITION BY Phase, Test),
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogicalReads) OVER (PARTITION BY Phase, Test),
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY Writes)       OVER (PARTITION BY Phase, Test),
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogKB)        OVER (PARTITION BY Phase, Test)
    FROM FitLifeHub.dbo.WriteCostResult WHERE Run >= 1
)
SELECT o.Test,
       CAST(o.Cpu AS int) Cpu_Original, CAST(i.Cpu AS int) Cpu_Index,
       CAST(o.Ms AS int) Ms_Original,   CAST(i.Ms AS int) Ms_Index,
       CAST(o.Reads AS bigint) Reads_Original, CAST(i.Reads AS bigint) Reads_Index,
       CAST(o.Wr AS bigint) Writes_Original,   CAST(i.Wr AS bigint) Writes_Index,
       CAST(o.LogKB AS bigint) LogKB_Original, CAST(i.LogKB AS bigint) LogKB_Index,
       CAST((i.Ms - o.Ms) * 100.0 / NULLIF(o.Ms,0) AS decimal(6,1)) AS [TangElapsed_%],
       CAST((i.LogKB - o.LogKB) * 100.0 / NULLIF(o.LogKB,0) AS decimal(6,1)) AS [TangLog_%]
FROM m o JOIN m i ON i.Test = o.Test AND o.Phase = N'Original' AND i.Phase = N'Index';
------------------------------------------------------------------------------------- */