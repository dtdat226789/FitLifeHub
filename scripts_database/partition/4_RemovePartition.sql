/*
    FitLifeHub - Giai doan 2: GO PARTITION KHOI dbo.CHECKIN (quay lai trang thai khong partition)
    File: database/partition/0_RemovePartition.sql

    Muc dich: dua CHECKIN ve cau truc goc de do lai cac Phase Original/Index sau khi da thu Partition.
      1. Drop FK_DIEUCHINH_CHECKIN_CHECKIN, drop CIX_CHECKIN_TGVao (MOVE TO [PRIMARY]), drop PK_CHECKIN (NONCLUSTERED).
      2. Tao lai PK_CHECKIN dang CLUSTERED (MaCheckIn) tren [PRIMARY] va FK.
      3. Drop PARTITION SCHEME PS_CheckIn_Monthly va PARTITION FUNCTION PF_CheckIn_Monthly neu khong con ai dung.
    Index UX_/IX_ cua nhom Index (neu dang co) KHONG bi xoa; chung duoc xay lai tu dong khi doi clustered index.
    Chay lai nhieu lan an toan (idempotent). Chi dung tren FitLifeHub.
*/
USE FitLifeHub;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    IF EXISTS (SELECT 1 FROM sys.foreign_keys
               WHERE parent_object_id = OBJECT_ID(N'dbo.DIEUCHINH_CHECKIN') AND name = N'FK_DIEUCHINH_CHECKIN_CHECKIN')
    BEGIN
        ALTER TABLE dbo.DIEUCHINH_CHECKIN DROP CONSTRAINT FK_DIEUCHINH_CHECKIN_CHECKIN;
        PRINT N'[OK] Da drop FK_DIEUCHINH_CHECKIN_CHECKIN.';
    END;

    IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECKIN') AND name = N'CIX_CHECKIN_TGVao')
    BEGIN
        DROP INDEX CIX_CHECKIN_TGVao ON dbo.CHECKIN WITH (MOVE TO [PRIMARY]);
        PRINT N'[OK] Da drop CIX_CHECKIN_TGVao (bang chuyen ve [PRIMARY]).';
    END;

    -- PK_CHECKIN: neu dang NONCLUSTERED thi drop de tao lai CLUSTERED
    IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.CHECKIN') AND name = N'PK_CHECKIN' AND type_desc = N'NONCLUSTERED')
    BEGIN
        ALTER TABLE dbo.CHECKIN DROP CONSTRAINT PK_CHECKIN;
        PRINT N'[OK] Da drop PK_CHECKIN (NONCLUSTERED).';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE parent_object_id = OBJECT_ID(N'dbo.CHECKIN') AND name = N'PK_CHECKIN')
    BEGIN
        ALTER TABLE dbo.CHECKIN ADD CONSTRAINT PK_CHECKIN PRIMARY KEY CLUSTERED (MaCheckIn) ON [PRIMARY];
        PRINT N'[OK] Da tao lai PK_CHECKIN (CLUSTERED) tren [PRIMARY].';
    END;

    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys
                   WHERE parent_object_id = OBJECT_ID(N'dbo.DIEUCHINH_CHECKIN') AND name = N'FK_DIEUCHINH_CHECKIN_CHECKIN')
    BEGIN
        ALTER TABLE dbo.DIEUCHINH_CHECKIN ADD CONSTRAINT FK_DIEUCHINH_CHECKIN_CHECKIN
            FOREIGN KEY (MaCheckIn) REFERENCES dbo.CHECKIN (MaCheckIn);
        PRINT N'[OK] Da tao lai FK_DIEUCHINH_CHECKIN_CHECKIN.';
    END;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

-- Xoa partition scheme / function neu khong con doi tuong nao dung (index aligned con sot se chan viec nay)
IF EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'PS_CheckIn_Monthly')
BEGIN
    IF EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.partition_schemes ps ON ps.data_space_id = i.data_space_id
               WHERE ps.name = N'PS_CheckIn_Monthly')
        PRINT N'[CANH BAO] Van con index dung PS_CheckIn_Monthly; khong xoa duoc partition scheme. Tao lai index do tren [PRIMARY] roi chay lai file nay.';
    ELSE
    BEGIN
        DROP PARTITION SCHEME PS_CheckIn_Monthly;
        PRINT N'[OK] Da drop PARTITION SCHEME PS_CheckIn_Monthly.';
    END
END;
GO
IF EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'PF_CheckIn_Monthly')
   AND NOT EXISTS (SELECT 1 FROM sys.partition_schemes ps JOIN sys.partition_functions pf ON pf.function_id = ps.function_id
                   WHERE pf.name = N'PF_CheckIn_Monthly')
BEGIN
    DROP PARTITION FUNCTION PF_CheckIn_Monthly;
    PRINT N'[OK] Da drop PARTITION FUNCTION PF_CheckIn_Monthly.';
END;
GO

SELECT i.name AS TenIndex, i.type_desc AS LoaiIndex, ds.name AS DataSpace, ds.type_desc AS LoaiDataSpace
FROM sys.indexes i JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
WHERE i.object_id = OBJECT_ID(N'dbo.CHECKIN') AND i.index_id > 0 ORDER BY i.index_id;
GO