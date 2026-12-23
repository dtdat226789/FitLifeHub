/*
    FitLife Hub - Giai doan 2
    File: 4_CompareAndInventory.sql
    CHAY O FitLifeHub (ban toi uu), SAU khi da chay 3_Benchmark.sql o ca hai CSDL.
    Doc ket qua baseline tu FitLifeHub_Original.dbo.BenchmarkResult (Phase 'Original') va
    ket qua cua FitLifeHub tu dbo.BenchmarkResult (Phase 'Index', 'Partition', 'IndexPartition'; trang thai nao chua do se de NULL).
    Neu ten CSDL khac, thay 'FitLifeHub_Original' trong file nay.
    PHAN A: so sanh theo tung truy van (TRUNG VI cac lan chay RunNo >= 1; RunNo 0 la lan khoi dong, bi bo): reads, CPU, thoi gian, % giam so voi Original.
    PHAN B: tong hop ca he thong theo trang thai.
    PHAN C: danh muc index hien co (chay duoc o ca hai CSDL; Original ky vong khong co index UX_/IX_) + dung luong + so lan duoc dung.
    PHAN A2: do phan tan (min / trung vi / max) cua reads va thoi gian theo tung truy van va Phase.
    Luu UTF-8 co BOM. Chua chay tren SQL Server; da kiem tra cu phap bang sqlglot.
*/
USE FitLifeHub;   -- doc ket qua Original qua ten ba phan; PHAN C co the chay them o FitLifeHub_Original (doi dong USE)
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ===== PHAN A: SO SANH THEO TUNG TRUY VAN (so voi Original) ===== */
;WITH r AS (
    SELECT Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs FROM FitLifeHub_Original.dbo.BenchmarkResult WHERE Phase = N'Original' AND RunNo >= 1
    UNION ALL
    SELECT Phase, RunNo, QueryId, LogicalReads, CpuMs, ElapsedUs FROM dbo.BenchmarkResult WHERE Phase <> N'Original' AND RunNo >= 1
), t AS (
    SELECT DISTINCT QueryId, Phase,
           CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogicalReads) OVER (PARTITION BY QueryId, Phase) AS decimal(18,1)) AS Reads,
           CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CpuMs)        OVER (PARTITION BY QueryId, Phase) AS decimal(18,1)) AS CpuMs,
           CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ElapsedUs)    OVER (PARTITION BY QueryId, Phase) AS decimal(18,1)) / 1000.0 AS ElapsedMs
    FROM r
)
SELECT o.QueryId,
       o.Reads AS Reads_Original,
       i.Reads AS Reads_Index,           CAST(100.0 * (o.Reads - i.Reads)  / NULLIF(o.Reads, 0) AS decimal(6,1)) AS GiamReads_Index_Pct,
       p.Reads AS Reads_Partition,       CAST(100.0 * (o.Reads - p.Reads)  / NULLIF(o.Reads, 0) AS decimal(6,1)) AS GiamReads_Partition_Pct,
       ip.Reads AS Reads_IndexPartition, CAST(100.0 * (o.Reads - ip.Reads) / NULLIF(o.Reads, 0) AS decimal(6,1)) AS GiamReads_IndexPartition_Pct,
       o.CpuMs AS Cpu_Original, i.CpuMs AS Cpu_Index, p.CpuMs AS Cpu_Partition, ip.CpuMs AS Cpu_IndexPartition,
       CAST(o.ElapsedMs AS decimal(12,2))  AS Ms_Original,
       CAST(i.ElapsedMs AS decimal(12,2))  AS Ms_Index,
       CAST(p.ElapsedMs AS decimal(12,2))  AS Ms_Partition,
       CAST(ip.ElapsedMs AS decimal(12,2)) AS Ms_IndexPartition
FROM t o
LEFT JOIN t i  ON i.QueryId  = o.QueryId AND i.Phase  = N'Index'
LEFT JOIN t p  ON p.QueryId  = o.QueryId AND p.Phase  = N'Partition'
LEFT JOIN t ip ON ip.QueryId = o.QueryId AND ip.Phase = N'IndexPartition'
WHERE o.Phase = N'Original'
ORDER BY o.QueryId;
GO

/* ===== PHAN A2: PHAN TAN THEO TUNG TRUY VAN (min / trung vi / max, RunNo >= 1) ===== */
;WITH r AS (
    SELECT Phase, RunNo, QueryId, LogicalReads, ElapsedUs FROM FitLifeHub_Original.dbo.BenchmarkResult WHERE Phase = N'Original' AND RunNo >= 1
    UNION ALL
    SELECT Phase, RunNo, QueryId, LogicalReads, ElapsedUs FROM dbo.BenchmarkResult WHERE Phase <> N'Original' AND RunNo >= 1
)
SELECT DISTINCT QueryId, Phase,
       COUNT(*) OVER (PARTITION BY QueryId, Phase) AS SoLan,
       MIN(LogicalReads) OVER (PARTITION BY QueryId, Phase) AS Reads_Min,
       CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY LogicalReads) OVER (PARTITION BY QueryId, Phase) AS decimal(18,1)) AS Reads_Median,
       MAX(LogicalReads) OVER (PARTITION BY QueryId, Phase) AS Reads_Max,
       CAST(MIN(ElapsedUs) OVER (PARTITION BY QueryId, Phase) / 1000.0 AS decimal(12,2)) AS Ms_Min,
       CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ElapsedUs) OVER (PARTITION BY QueryId, Phase) / 1000.0 AS decimal(12,2)) AS Ms_Median,
       CAST(MAX(ElapsedUs) OVER (PARTITION BY QueryId, Phase) / 1000.0 AS decimal(12,2)) AS Ms_Max
FROM r
ORDER BY QueryId, Phase;
GO

/* ===== PHAN B: TONG HOP (ca he thong; tong moi lan chay, lay trung vi cac lan RunNo >= 1) ===== */
;WITH r AS (
    SELECT Phase, RunNo, LogicalReads, CpuMs, ElapsedUs FROM FitLifeHub_Original.dbo.BenchmarkResult WHERE Phase = N'Original' AND RunNo >= 1
    UNION ALL
    SELECT Phase, RunNo, LogicalReads, CpuMs, ElapsedUs FROM dbo.BenchmarkResult WHERE Phase <> N'Original' AND RunNo >= 1
), run_total AS (
    SELECT Phase, RunNo, SUM(LogicalReads) AS Reads, SUM(CpuMs) AS CpuMs, SUM(ElapsedUs) / 1000.0 AS Ms
    FROM r GROUP BY Phase, RunNo
)
SELECT DISTINCT Phase,
       CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY Reads) OVER (PARTITION BY Phase) AS decimal(18,1)) AS TongReads_TrungVi,
       CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CpuMs) OVER (PARTITION BY Phase) AS decimal(18,1)) AS TongCpuMs_TrungVi,
       CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY Ms)    OVER (PARTITION BY Phase) AS decimal(18,1)) AS TongMs_TrungVi
FROM run_total;
GO

/* ===== PHAN C: DANH MUC INDEX HIEN CO ===== */
-- So index do nhom tao (ten bat dau UX_ hoac IX_, tru PK): ky vong 20 index chinh + 5 tuy chon neu da tao.
SELECT s.name AS [Schema], o.name AS Bang, i.name AS TenIndex,
       CASE WHEN i.is_unique = 1 THEN N'UNIQUE' ELSE N'' END AS LoaiUnique,
       CASE WHEN i.has_filter = 1 THEN i.filter_definition ELSE NULL END AS DieuKienLoc,
       STUFF((SELECT N', ' + c.name + CASE WHEN ic.is_descending_key = 1 THEN N' DESC' ELSE N'' END
              FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
              WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
              ORDER BY ic.key_ordinal FOR XML PATH(N'')), 1, 2, N'') AS CotKhoa,
       STUFF((SELECT N', ' + c.name
              FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
              WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 1
              ORDER BY c.name FOR XML PATH(N'')), 1, 2, N'') AS CotInclude,
       CAST(SUM(ps.used_page_count) * 8 / 1024.0 AS decimal(12,2)) AS DungLuong_MB,
       MAX(us.user_seeks) AS Seeks, MAX(us.user_scans) AS Scans, MAX(us.user_updates) AS Updates
FROM sys.indexes i
JOIN sys.objects o ON o.object_id = i.object_id AND o.type = 'U'
JOIN sys.schemas s ON s.schema_id = o.schema_id
LEFT JOIN sys.dm_db_partition_stats ps ON ps.object_id = i.object_id AND ps.index_id = i.index_id
LEFT JOIN sys.dm_db_index_usage_stats us ON us.object_id = i.object_id AND us.index_id = i.index_id AND us.database_id = DB_ID()
WHERE i.type_desc = N'NONCLUSTERED' AND i.is_primary_key = 0
  AND (i.name LIKE N'UX[_]%' OR i.name LIKE N'IX[_]%')
GROUP BY s.name, o.name, i.name, i.object_id, i.index_id, i.is_unique, i.has_filter, i.filter_definition
ORDER BY o.name, i.name;
GO

-- Dem nhanh so index theo loai
SELECT COUNT(*) AS TongSoIndex,
       SUM(CASE WHEN is_unique = 1 THEN 1 ELSE 0 END) AS SoUnique,
       SUM(CASE WHEN has_filter = 1 THEN 1 ELSE 0 END) AS SoFiltered
FROM sys.indexes
WHERE type_desc = N'NONCLUSTERED' AND is_primary_key = 0 AND (name LIKE N'UX[_]%' OR name LIKE N'IX[_]%');
GO