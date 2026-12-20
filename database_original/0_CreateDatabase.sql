USE master;
GO

IF DB_ID(N'FitLifeHub_Original') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub_Original;
END;
GO

-- [Bổ sung] Môi trường đồ án: SIMPLE để log không phình khi nạp ~3 triệu dòng mẫu
ALTER DATABASE [FitLifeHub_Original] SET RECOVERY SIMPLE;
GO

SELECT name
FROM sys.databases
WHERE name = N'FitLifeHub_Original';
GO