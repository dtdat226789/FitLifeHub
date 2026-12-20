USE master;
GO

IF DB_ID(N'FitLifeHub') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub;

END;
GO

-- [Bổ sung] Môi trường đồ án: SIMPLE để log không phình khi nạp ~3 triệu dòng mẫu
ALTER DATABASE [FitLifeHub] SET RECOVERY SIMPLE;
GO

SELECT name
FROM sys.databases
WHERE name = N'FitLifeHub';
GO