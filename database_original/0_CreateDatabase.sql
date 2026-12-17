USE master;
GO

IF DB_ID(N'FitLifeHub_Original') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub_Original;
END;
GO

SELECT name
FROM sys.databases
WHERE name = N'FitLifeHub_Original';
GO