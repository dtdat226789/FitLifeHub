/*
    FitLifeHub - Giai doan 3: Kiem tra phan bo du lieu vao cac Partition
    File: database/partition/2_VerifyDistribution.sql
*/

USE FitLifeHub;
GO

SET NOCOUNT ON;
GO

/* 1. So dong chi tiet tren tung Partition (1..37) cua dbo.CHECKIN (CIX_CHECKIN_TGVao) */
SELECT
    p.partition_number                                      AS PartitionNumber,
    CONVERT(VARCHAR(19), prv.value, 120)                    AS MocBatDau_RANGE_RIGHT,
    p.rows                                                  AS SoDong
FROM sys.partitions p
INNER JOIN sys.indexes i
    ON p.object_id = i.object_id
   AND p.index_id  = i.index_id
LEFT JOIN sys.partition_schemes ps
    ON i.data_space_id = ps.data_space_id
LEFT JOIN sys.partition_functions pf
    ON ps.function_id = pf.function_id
LEFT JOIN sys.partition_range_values prv
    ON pf.function_id = prv.function_id
   AND prv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID(N'dbo.CHECKIN')
  AND i.index_id  = 1 -- CLUSTERED INDEX (CIX_CHECKIN_TGVao)
ORDER BY p.partition_number;
GO

/* 2. Doi chieu tong so dong giua sys.partitions va COUNT(*) */
SELECT
    (SELECT SUM(p.rows)
     FROM sys.partitions p
     WHERE p.object_id = OBJECT_ID(N'dbo.CHECKIN') AND p.index_id = 1) AS TongTheoPartitions,
    (SELECT COUNT(*) FROM dbo.CHECKIN)                                 AS TongTheoCountBang;
GO

/* 3. Kiem tra du lieu ngoai pham vi 2024-2026 (Partition 1 hoac Partition 37) */
SELECT
    SUM(CASE WHEN $PARTITION.PF_CheckIn_Monthly(TGVao) = 1  THEN 1 ELSE 0 END) AS SoDong_Truoc_2024,
    SUM(CASE WHEN $PARTITION.PF_CheckIn_Monthly(TGVao) = 37 THEN 1 ELSE 0 END) AS SoDong_Tu_12_2026_TroDi
FROM dbo.CHECKIN;
GO

/* 4. Thong ke nhanh do lech giua cac partition co du lieu */
SELECT
    COUNT(*)  AS SoPartitionCoDuLieu,
    MIN(rows) AS MinDong_PartitionCoDuLieu,
    MAX(rows) AS MaxDong_PartitionCoDuLieu,
    AVG(rows) AS AvgDong_PartitionCoDuLieu
FROM sys.partitions
WHERE object_id = OBJECT_ID(N'dbo.CHECKIN')
  AND index_id  = 1
  AND rows > 0;
GO
