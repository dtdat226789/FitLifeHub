/* USE FitLifeHub_Original;
GO

SELECT
    @@SERVERNAME AS ServerName,
    DB_NAME() AS CurrentDatabase;
*/
USE [FitLifeHub_Original];
GO

DECLARE @Counts TABLE (
    SchemaName sysname,
    TableName sysname,
    SoLuongBanGhi bigint
);

DECLARE @SchemaName sysname;
DECLARE @TableName sysname;
DECLARE @Count bigint;
DECLARE @Sql nvarchar(max);

DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.name, t.name
    FROM sys.tables AS t
    JOIN sys.schemas AS s ON s.schema_id = t.schema_id
    WHERE t.is_ms_shipped = 0;

OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @SchemaName, @TableName;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Count = 0;
    SET @Sql = N'SELECT @TableCount = COUNT_BIG(*) FROM '
             + QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@TableName);

    EXEC sys.sp_executesql
        @Sql,
        N'@TableCount bigint OUTPUT',
        @TableCount = @Count OUTPUT;

    INSERT INTO @Counts (SchemaName, TableName, SoLuongBanGhi)
    VALUES (@SchemaName, @TableName, @Count);

    FETCH NEXT FROM table_cursor INTO @SchemaName, @TableName;
END;

CLOSE table_cursor;
DEALLOCATE table_cursor;

SELECT SchemaName, TableName, SoLuongBanGhi
FROM @Counts
ORDER BY SchemaName, TableName;