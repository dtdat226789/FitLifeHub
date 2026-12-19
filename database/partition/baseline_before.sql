/*
    FitLifeHub - Giai doan 0: Chuan bi va do moc truoc khi Partition (Baseline)
    Muc dich:
      1. Backup database truoc khi thay doi cau truc vat ly.
      2. Kiem tra pham vi va so luong du lieu trong bang dbo.CHECKIN.
      3. Do hieu nang (logical reads, CPU time, elapsed time) cua 5 truy van
         loc theo TGVao truoc khi ap dung Partition.

    Huong dan su dung:
      - Thay <TenDatabase> va <DuongDanFileBackup> o Phan 1 roi chay rieng lenh BACKUP.
      - Khi chay Phan 3 (5 truy van moc), xem tab Messages trong SSMS/Azure Data Studio
        de ghi lai logical reads va elapsed time vao file baseline_before.md.
*/

USE FitLifeHub; -- Doi lai ten database cua ban neu khac
GO

/* =========================================================
   PHAN 1: BACKUP DATABASE TRUOC KHI PARTITION
   (Bo comment va dien dung ten database + duong dan luu file .bak)
   ========================================================= */
/*
BACKUP DATABASE [<TenDatabase>]
TO DISK = N'<DuongDanFileBackup>\FitLifeHub_BeforePartition.bak'
WITH FORMAT,
     INIT,
     NAME = N'FitLifeHub - Full Backup Before Partition',
     STATS = 10;
GO
*/


/* =========================================================
   PHAN 2: KIEM TRA DU LIEU MAU TRONG BANG dbo.CHECKIN
   ========================================================= */
SELECT
    COUNT(*)        AS TongSoDong,
    MIN(TGVao)      AS TGVao_NhoNhat,
    MAX(TGVao)      AS TGVao_LonNhat
FROM dbo.CHECKIN;
GO

-- Kiem tra phan bo so dong theo tung thang (giup chon moc Partition phu hop)
SELECT
    YEAR(TGVao)     AS Nam,
    MONTH(TGVao)    AS Thang,
    COUNT(*)        AS SoLuotCheckIn
FROM dbo.CHECKIN
GROUP BY YEAR(TGVao), MONTH(TGVao)
ORDER BY Nam, Thang;
GO


/* =========================================================
   PHAN 3: BO 5 TRUY VAN MOC (TRUOC KHI PARTITION)
   Luu y: Chi so can ghi nhan nam o tab Messages:
     - Table 'CHECKIN'. Scan count ..., logical reads ...
     - SQL Server Execution Times: CPU time = ... ms, elapsed time = ... ms.
   ========================================================= */

-- [Tuy chon] Xoa cache de do o trang thai doc tu dia (Cold Cache)
-- Bo comment 2 dong duoi neu muon do Cold Cache cho ca truoc va sau khi Partition:
-- CHECKPOINT;
-- DBCC DROPCLEANBUFFERS;
-- GO

/* ---------------------------------------------------------
   Q1: Thong ke tong luot check-in trong 1 thang (Thang 05/2025)
   --------------------------------------------------------- */
SET STATISTICS IO, TIME ON;
SELECT
    COUNT(*)                                        AS TongLuotCheckIn,
    SUM(CASE WHEN TuDongDong = 1 THEN 1 ELSE 0 END) AS SoLuotTuDongDong
FROM dbo.CHECKIN
WHERE TGVao >= '2025-05-01 00:00:00'
  AND TGVao <  '2025-06-01 00:00:00';
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q2: Kiem tra luot check-in khung gio cao diem trong ngay (17h-20h)
   (Lien quan Van de 1: Nghen check-in gio cao diem)
   --------------------------------------------------------- */
SET STATISTICS IO, TIME ON;
SELECT
    c.MaCheckIn,
    c.TGVao,
    c.TGRa,
    c.MaDK,
    c.MaTB
FROM dbo.CHECKIN c
WHERE c.TGVao >= '2025-05-15 17:00:00'
  AND c.TGVao <  '2025-05-15 20:00:00'
ORDER BY c.TGVao;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q3: Bao cao luot check-in theo chi nhanh & khung gio trong 1 thang
   (Lien quan Van de 3: Bao cao ty le lap day phong tap)
   --------------------------------------------------------- */
SET STATISTICS IO, TIME ON;
SELECT
    cn.MaCN,
    cn.TenCN,
    DATEPART(HOUR, c.TGVao) AS KhungGio,
    COUNT(*)                AS SoLuotCheckIn
FROM dbo.CHECKIN c
INNER JOIN dbo.THIETBI tb  ON c.MaTB = tb.MaTB
INNER JOIN dbo.CHINHANH cn ON tb.MaCN = cn.MaCN
WHERE c.TGVao >= '2025-06-01 00:00:00'
  AND c.TGVao <  '2025-07-01 00:00:00'
GROUP BY cn.MaCN, cn.TenCN, DATEPART(HOUR, c.TGVao)
ORDER BY cn.MaCN, KhungGio;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q4: Thong ke tan suat su dung thiet bi/cua kiem soat theo chi nhanh trong 1 quy (Quy 1/2025)
   --------------------------------------------------------- */
SET STATISTICS IO, TIME ON;
SELECT
    tb.MaCN,
    tb.MaTB,
    tb.LoaiTB,
    COUNT(*) AS SoLuotQuet
FROM dbo.CHECKIN c
INNER JOIN dbo.THIETBI tb ON c.MaTB = tb.MaTB
WHERE c.TGVao >= '2025-01-01 00:00:00'
  AND c.TGVao <  '2025-04-01 00:00:00'
GROUP BY tb.MaCN, tb.MaTB, tb.LoaiTB
ORDER BY SoLuotQuet DESC;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q5: Tra cuu lich su tap luyen trong 6 thang dau nam 2025
   kem thong tin goi dang ky & hoa don
   --------------------------------------------------------- */
SET STATISTICS IO, TIME ON;
SELECT TOP (100)
    hd.MaHV,
    c.MaCheckIn,
    c.TGVao,
    c.TGRa,
    dk.MaDK,
    tb.MaCN
FROM dbo.CHECKIN c
INNER JOIN dbo.GOI_DANGKY dk ON c.MaDK = dk.MaDK
INNER JOIN dbo.HOADON hd     ON dk.MaHD = hd.MaHD
INNER JOIN dbo.THIETBI tb    ON c.MaTB = tb.MaTB
WHERE c.TGVao >= '2025-01-01 00:00:00'
  AND c.TGVao <  '2025-07-01 00:00:00'
ORDER BY c.TGVao DESC;
SET STATISTICS IO, TIME OFF;
GO
