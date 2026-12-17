/*
    FitLifeHub_Original - reset generated/application data.

    This permanently deletes rows from the 25 application tables below.
    It keeps the databases, tables, constraints, and indexes.
    Run only when you intend to empty FitLifeHub_Original.
*/

SET NOCOUNT ON;

DECLARE @Databases TABLE (DatabaseName sysname PRIMARY KEY);
INSERT INTO @Databases (DatabaseName)
VALUES (N'FitLifeHub_Original');

DECLARE @DatabaseName sysname;
DECLARE @Sql nvarchar(max);
DECLARE @MissingDatabase sysname;

SELECT TOP (1) @MissingDatabase = DatabaseName
FROM @Databases
WHERE DB_ID(DatabaseName) IS NULL;

IF @MissingDatabase IS NOT NULL
BEGIN
    DECLARE @ErrorMessage nvarchar(2048) =
        N'Reset stopped: database ' + QUOTENAME(@MissingDatabase) + N' does not exist.';
    THROW 51000, @ErrorMessage, 1;
END;

CREATE TABLE #RequiredTables (TableName sysname PRIMARY KEY);
INSERT INTO #RequiredTables (TableName)
VALUES
    (N'CHINHANH'), (N'DICHVU'), (N'CHINHANH_DICHVU'), (N'GOIDICHVU'),
    (N'SANPHAM'), (N'THIETBI'), (N'NHANVIEN'), (N'LICHSU_CONGTAC'),
    (N'LICHSU_LUONG'), (N'HOIVIEN'), (N'HANG'), (N'LOYALTY'),
    (N'CHITIEU_KY'), (N'LICHSU_HANG'), (N'HOADON'), (N'THANHTOAN'),
    (N'CT_HOADON'), (N'HOANTIEN'), (N'CT_HOANTIEN'), (N'GOI_DANGKY'),
    (N'CHECKIN'), (N'DIEUCHINH_CHECKIN'), (N'LICHHEN_PT'), (N'TONKHO'),
    (N'NHATKY_TONKHO');

DECLARE ValidationCursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT DatabaseName FROM @Databases ORDER BY DatabaseName;

OPEN ValidationCursor;
FETCH NEXT FROM ValidationCursor INTO @DatabaseName;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Sql = N'USE ' + QUOTENAME(@DatabaseName) + N';
    IF EXISTS (
        SELECT 1
        FROM #RequiredTables AS required
        WHERE OBJECT_ID(N''dbo.'' + required.TableName, N''U'') IS NULL
    )
        THROW 51001, N''Reset stopped: required application tables are missing.'', 1;';

    EXEC sys.sp_executesql @Sql;
    FETCH NEXT FROM ValidationCursor INTO @DatabaseName;
END;

CLOSE ValidationCursor;
DEALLOCATE ValidationCursor;

DECLARE DatabaseCursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT DatabaseName FROM @Databases ORDER BY DatabaseName;

OPEN DatabaseCursor;
FETCH NEXT FROM DatabaseCursor INTO @DatabaseName;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Sql = N'USE ' + QUOTENAME(@DatabaseName) + N';
    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM dbo.DIEUCHINH_CHECKIN;
        DELETE FROM dbo.LICHHEN_PT;
        DELETE FROM dbo.CHECKIN;
        DELETE FROM dbo.NHATKY_TONKHO;
        DELETE FROM dbo.CT_HOANTIEN;
        DELETE FROM dbo.HOANTIEN;
        DELETE FROM dbo.GOI_DANGKY;
        DELETE FROM dbo.THANHTOAN;
        DELETE FROM dbo.CT_HOADON;
        DELETE FROM dbo.HOADON;
        DELETE FROM dbo.CHITIEU_KY;
        DELETE FROM dbo.LICHSU_HANG;
        DELETE FROM dbo.LOYALTY;
        DELETE FROM dbo.TONKHO;
        DELETE FROM dbo.THIETBI;
        DELETE FROM dbo.LICHSU_CONGTAC;
        DELETE FROM dbo.LICHSU_LUONG;
        DELETE FROM dbo.CHINHANH_DICHVU;
        DELETE FROM dbo.GOIDICHVU;
        DELETE FROM dbo.SANPHAM;
        DELETE FROM dbo.DICHVU;
        DELETE FROM dbo.HOIVIEN;
        DELETE FROM dbo.HANG;
        DELETE FROM dbo.NHANVIEN;
        DELETE FROM dbo.CHINHANH;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;';

    EXEC sys.sp_executesql @Sql;
    PRINT N'Reset completed: ' + QUOTENAME(@DatabaseName);

    FETCH NEXT FROM DatabaseCursor INTO @DatabaseName;
END;

CLOSE DatabaseCursor;
DEALLOCATE DatabaseCursor;