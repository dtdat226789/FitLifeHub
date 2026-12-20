/*
    FitLifeHub - Giai doan 4: Kiem thu truy van & do hieu nang sau Partition
    File: database/partition/3_TestQueries_Benchmark.sql

    Muc dich:
      1. Chay lai dung 5 truy van moc (Q1-Q5) tu baseline_before.sql de so sanh
         logical reads va elapsed time sau khi Partition.
      2. Them 2 truy van kiem tra Partition Elimination (Q6: loc 1 thang, Q7: loc 1 quy).
      3. Them 1 truy van doi chung (Q8) co y KHONG loc theo TGVao de thay no quet
         toan bo 37 partition.

    Huong dan xem Partition Elimination (Actual Execution Plan):
      - Trong SSMS: Nhan Ctrl + M (hoac chon "Include Actual Execution Plan") truoc khi Execute.
      - Trong Azure Data Studio: Bam nut "Enable Actual Plan" (hoac Explain / Run with Actual Plan).
      - Sau khi chay, vao tab Execution Plan -> click chuot phai vao toan tu
        Clustered Index Seek / Clustered Index Scan tren bang dbo.CHECKIN -> chon Properties:
          + Kiem tra "Actual Partition Count": so partition thuc te da doc (vd: 1 cho 1 thang, 3 cho 1 quy).
          + Mo rong "Actual Partitions Accessed": danh sach so thu tu cac partition da truy cap.

    Luu y:
      - Moi truy van co CHECKPOINT; va DBCC DROPCLEANBUFFERS; phia truoc de xoa buffer pool
        (Cold Cache), giup so sanh cong bang giua cac lan do. CHI DUNG TREN MAY TEST/LOCAL,
        KHONG CHAY LENH NAY TREN HE THONG PRODUCTION.
*/

USE FitLifeHub;
GO

/* =========================================================
   PHAN 1: CHAY LAI 5 TRUY VAN MOC TU baseline_before.sql
   ========================================================= */

/* ---------------------------------------------------------
   Q1: Thong ke tong luot check-in trong 1 thang (Thang 05/2025)
   Ky vong Partition Elimination: chi quet 1 partition (thang 05/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    COUNT(*)                                        AS TongLuotCheckIn,
    SUM(CASE WHEN TuDongDong = 1 THEN 1 ELSE 0 END) AS SoLuotTuDongDong
FROM dbo.CHECKIN
WHERE TGVao >= CAST('2025-05-01 00:00:00' AS DATETIME2(0))
  AND TGVao <  CAST('2025-06-01 00:00:00' AS DATETIME2(0));
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q2: Kiem tra luot check-in khung gio cao diem trong ngay (17h-20h)
   (Lien quan Van de 1: Nghen check-in gio cao diem)
   Ky vong Partition Elimination: chi quet 1 partition (thang 05/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    c.MaCheckIn,
    c.TGVao,
    c.TGRa,
    c.MaDK,
    c.MaTB
FROM dbo.CHECKIN c
WHERE c.TGVao >= CAST('2025-05-15 17:00:00' AS DATETIME2(0))
  AND c.TGVao <  CAST('2025-05-15 20:00:00' AS DATETIME2(0))
ORDER BY c.TGVao;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q3: Bao cao luot check-in theo chi nhanh & khung gio trong 1 thang
   (Lien quan Van de 3: Bao cao ty le lap day phong tap)
   Ky vong Partition Elimination: chi quet 1 partition (thang 06/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    cn.MaCN,
    cn.TenCN,
    DATEPART(HOUR, c.TGVao) AS KhungGio,
    COUNT(*)                AS SoLuotCheckIn
FROM dbo.CHECKIN c
INNER JOIN dbo.THIETBI tb  ON c.MaTB = tb.MaTB
INNER JOIN dbo.CHINHANH cn ON tb.MaCN = cn.MaCN
WHERE c.TGVao >= CAST('2025-06-01 00:00:00' AS DATETIME2(0))
  AND c.TGVao <  CAST('2025-07-01 00:00:00' AS DATETIME2(0))
GROUP BY cn.MaCN, cn.TenCN, DATEPART(HOUR, c.TGVao)
ORDER BY cn.MaCN, KhungGio;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q4: Thong ke tan suat su dung thiet bi/cua kiem soat theo chi nhanh trong 1 quy (Quy 1/2025)
   Ky vong Partition Elimination: chi quet 3 partition (thang 01, 02, 03/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    tb.MaCN,
    tb.MaTB,
    tb.LoaiTB,
    COUNT(*) AS SoLuotQuet
FROM dbo.CHECKIN c
INNER JOIN dbo.THIETBI tb ON c.MaTB = tb.MaTB
WHERE c.TGVao >= CAST('2025-01-01 00:00:00' AS DATETIME2(0))
  AND c.TGVao <  CAST('2025-04-01 00:00:00' AS DATETIME2(0))
GROUP BY tb.MaCN, tb.MaTB, tb.LoaiTB
ORDER BY SoLuotQuet DESC;
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q5: Tra cuu lich su tap luyen trong 6 thang dau nam 2025
   kem thong tin goi dang ky & hoa don
   Ky vong Partition Elimination: chi quet 6 partition (thang 01 -> 06/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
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
WHERE c.TGVao >= CAST('2025-01-01 00:00:00' AS DATETIME2(0))
  AND c.TGVao <  CAST('2025-07-01 00:00:00' AS DATETIME2(0))
ORDER BY c.TGVao DESC;
SET STATISTICS IO, TIME OFF;
GO


/* =========================================================
   PHAN 2: 2 TRUY VAN KIEM TRA PARTITION ELIMINATION (Q6, Q7)
   ========================================================= */

/* ---------------------------------------------------------
   Q6: Kiem tra Partition Elimination - Loc dung 1 thang (Thang 08/2025)
   Ky vong: Actual Partition Count = 1 (chi quet partition cua thang 08/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    COUNT(*)   AS TongLuotThang08,
    MIN(TGVao) AS LuotDauTien,
    MAX(TGVao) AS LuotCuoiCung
FROM dbo.CHECKIN
WHERE TGVao >= CAST('2025-08-01 00:00:00' AS DATETIME2(0))
  AND TGVao <  CAST('2025-09-01 00:00:00' AS DATETIME2(0));
SET STATISTICS IO, TIME OFF;
GO

/* ---------------------------------------------------------
   Q7: Kiem tra Partition Elimination - Loc dung 1 quy (Quy 3/2025: thang 07, 08, 09)
   Ky vong: Actual Partition Count = 3 (chi quet 3 partition cua Quy 3/2025)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    YEAR(TGVao)  AS Nam,
    MONTH(TGVao) AS Thang,
    COUNT(*)     AS SoLuotCheckIn
FROM dbo.CHECKIN
WHERE TGVao >= CAST('2025-07-01 00:00:00' AS DATETIME2(0))
  AND TGVao <  CAST('2025-10-01 00:00:00' AS DATETIME2(0))
GROUP BY YEAR(TGVao), MONTH(TGVao)
ORDER BY Nam, Thang;
SET STATISTICS IO, TIME OFF;
GO


/* =========================================================
   PHAN 3: TRUY VAN DOI CHUNG KHONG LOC THEO TGVao (Q8)
   ========================================================= */

/* ---------------------------------------------------------
   Q8: Truy van doi chung - Co y KHONG co dieu kien tren TGVao
   Ky vong: Khong co Partition Elimination -> quet toan bo 37 partition
            (Actual Partition Count = 37)
   --------------------------------------------------------- */
CHECKPOINT;
DBCC DROPCLEANBUFFERS;
GO
SET STATISTICS IO, TIME ON;
SELECT
    COUNT(*) AS TongLuotTuDongDongToanHeThong
FROM dbo.CHECKIN
WHERE TuDongDong = 1;
SET STATISTICS IO, TIME OFF;
GO
