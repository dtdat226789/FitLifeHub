/* =====================================================================
   FitLife Hub - Giai đoạn 2 - THIẾT KẾ VẬT LÝ (chỉ CSDL FitLifeHub)
   File 4_Partition.sql: phần BỔ SUNG cho partition bảng CHECKIN.

   Partition chính do nhóm thiết kế ở database/partition/1_CreatePartition.sql:
     PF_CheckIn_Monthly / PS_CheckIn_Monthly (RANGE RIGHT theo tháng của TGVao, 36 mốc 2024-01 → 2026-12),
     clustered index CIX_CHECKIN_TGVao (TGVao, MaCheckIn), PK_CHECKIN chuyển thành NONCLUSTERED.
   Phân tích và số đo của phần đó: database/partition/0_Analysis_Design.md.

   Thứ tự chạy: 0 → 1 → 2 → database/partition/1_CreatePartition.sql → file này → (nạp dữ liệu) → 5..8.
   File này thêm:
     - sp_Partition_ThemThang: cửa sổ trượt, luôn giữ sẵn partition RỖNG cho tháng kế tiếp
       (xử lý nhược điểm "phải SPLIT định kỳ sau 2026" nêu trong 0_Analysis_Design.md).
       Được gọi trong job hằng đêm sp_Job_HangDem (7_BangTongHop_Job.sql).
     - vw_CheckIn_Partition: xem số dòng từng partition để chụp minh chứng.
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE [FitLifeHub];
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i
               JOIN sys.partition_schemes ps ON ps.data_space_id = i.data_space_id
               WHERE i.object_id = OBJECT_ID(N'dbo.CHECKIN') AND i.name = N'CIX_CHECKIN_TGVao'
                 AND ps.name = N'PS_CheckIn_Monthly')
    THROW 50691, N'CHECKIN chưa được phân vùng: chạy database/partition/1_CreatePartition.sql trước file này.', 1;
GO

/* Chạy đầu mỗi tháng là đủ (job hằng đêm gọi lại cũng không sao: không có gì để thêm thì thoát ngay).
   Partition tháng kế tiếp được tách khi còn RỖNG nên SPLIT không phải di chuyển dữ liệu. */
CREATE OR ALTER PROCEDURE dbo.sp_Partition_ThemThang AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Can DATE = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(GETDATE()), MONTH(GETDATE()), 1));
    DECLARE @Max DATE = (SELECT MAX(CAST(v.value AS DATE)) FROM sys.partition_range_values v
                         JOIN sys.partition_functions f ON f.function_id = v.function_id
                         WHERE f.name = N'PF_CheckIn_Monthly');
    WHILE @Max < @Can
    BEGIN
        SET @Max = DATEADD(MONTH, 1, @Max);
        ALTER PARTITION SCHEME PS_CheckIn_Monthly NEXT USED [PRIMARY];
        ALTER PARTITION FUNCTION PF_CheckIn_Monthly() SPLIT RANGE (CAST(@Max AS DATETIME2(0)));
        PRINT N'Thêm partition tháng ' + CONVERT(CHAR(7), @Max, 23);
    END
END
GO

-- Xem số dòng từng partition (dùng chụp minh chứng)
CREATE OR ALTER VIEW dbo.vw_CheckIn_Partition AS
SELECT p.partition_number AS PartitionSo,
       CAST(prv.value AS DATE) AS TuThang,
       p.rows AS SoDong
FROM sys.partitions p
JOIN sys.indexes i ON i.object_id = p.object_id AND i.index_id = p.index_id
JOIN sys.partition_schemes ps ON ps.data_space_id = i.data_space_id
LEFT JOIN sys.partition_range_values prv ON prv.function_id = ps.function_id AND prv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID(N'dbo.CHECKIN') AND i.name = N'CIX_CHECKIN_TGVao';
GO
