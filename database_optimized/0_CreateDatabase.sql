USE master;
GO

EXEC master.sys.xp_create_subdir N'E:\adb';
GO

IF DB_ID(N'FitLifeHub') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub
    ON PRIMARY
    (
        NAME = N'FitLifeHub_dat',
        FILENAME = N'E:\adb\FitLifeHub.mdf',
        SIZE = 1GB,
        FILEGROWTH = 256MB
    )
    LOG ON
    (
        NAME = N'FitLifeHub_log',
        FILENAME = N'E:\adb\FitLifeHub_log.ldf',
        SIZE = 2GB,
        FILEGROWTH = 256MB
    );
END;
GO

ALTER DATABASE FitLifeHub SET RECOVERY SIMPLE;
GO

SELECT d.name, d.recovery_model_desc, f.physical_name, f.size * 8 / 1024 AS MB
FROM sys.databases d
JOIN sys.master_files f ON f.database_id = d.database_id
WHERE d.name = N'FitLifeHub'
ORDER BY f.type;
GO