USE master;
GO

IF DB_ID(N'FitLifeHub') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub;

END;
GO

SELECT name
FROM sys.databases
WHERE name = N'FitLifeHub';
GO