SELECT
    @@SERVERNAME AS ServerName,
    @@VERSION AS SQLServerVersion,
    DB_NAME() AS CurrentDatabase;
GO