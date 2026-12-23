USE master;
GO

EXEC master.sys.xp_create_subdir N'E:\adb';   -- nếu lỗi quyền, tạo thư mục E:\adb bằng tay rồi bỏ dòng này
GO

IF DB_ID(N'FitLifeHub_Original') IS NULL
BEGIN
    CREATE DATABASE FitLifeHub_Original
    ON PRIMARY
    (
        NAME = N'FitLifeHub_Original_dat',
        FILENAME = N'E:\adb\FitLifeHub_Original.mdf',
        SIZE = 1GB,
        FILEGROWTH = 256MB
    )
    LOG ON
    (
        NAME = N'FitLifeHub_Original_log',
        FILENAME = N'E:\adb\FitLifeHub_Original_log.ldf',
        SIZE = 2GB,
        FILEGROWTH = 256MB
    );
END;
GO

ALTER DATABASE FitLifeHub_Original SET RECOVERY SIMPLE;
GO

SELECT d.name, d.recovery_model_desc, f.physical_name, f.size * 8 / 1024 AS MB
FROM sys.databases d
JOIN sys.master_files f ON f.database_id = d.database_id
WHERE d.name = N'FitLifeHub_Original'
ORDER BY f.type;
GO