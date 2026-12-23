/*
    FitLifeHub - Giai doan 2: Thiet ke va cai dat Partition cho bang dbo.CHECKIN
    File: database/partition/1_CreatePartition.sql

    Muc dich:
      1. Tao PARTITION FUNCTION PF_CheckIn_Monthly (RANGE RIGHT, DATETIME2(0), 36 moc 2024-01-01 -> 2026-12-01).
      2. Tao PARTITION SCHEME PS_CheckIn_Monthly (ALL TO ([PRIMARY])).
      3. Chuyen PK_CHECKIN tu CLUSTERED sang NONCLUSTERED (xu ly an toan FK_DIEUCHINH_CHECKIN_CHECKIN).
      4. Tao CLUSTERED INDEX CIX_CHECKIN_TGVao tren (TGVao, MaCheckIn) gan vao PS_CheckIn_Monthly(TGVao).
      5. Kiem tra nhanh cau hinh Partition va FK sau khi cai dat.

    Tinh chat: Script co the chay lai nhieu lan (idempotent) nho kiem tra IF EXISTS / IF NOT EXISTS.

    [SUA DE TUONG THICH VOI CAC FILE INDEX (Index/1_Check_And_Drop, 2_Create_Indexes, 3_Benchmark, 4_Compare)]
      - Them SET QUOTED_IDENTIFIER ON / ANSI_NULLS ON...: bang CHECKIN co filtered index UX_CHECKIN_MaDK_Mo; neu thieu
        cac SET nay (sqlcmd mac dinh OFF) thi DROP/CREATE clustered index se bao loi 1934 vi phai dung lai filtered index.
      - Them BUOC 0 (bao cao index dang co tren CHECKIN) va canh bao o BUOC 5 neu co index phu bi "aligned" theo partition.
      - Khong doi ten PF_/PS_/CIX_ va khong dong vao index UX_/IX_ cua nhom Index.
      THU TU DE XUAT (de moi index cua nhom Index van nam o [PRIMARY], khong aligned):
        Index da cai -> chay file nay -> do Phase = IndexPartition -> go index (1_Check_And_Drop, PHAN 2) -> do Phase = Partition.
        Quay lai trang thai khong partition: chay 0_RemovePartition.sql.
      Neu muon tao index SAU khi da partition: tao UX_CHECKIN_MaDK_Mo bang ... ON [PRIMARY] (index UNIQUE khong chua TGVao
      khong the aligned) va kiem tra lai bang BUOC 5.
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

/* =========================================================
   BUOC 0: BAO CAO INDEX DANG CO TREN dbo.CHECKIN (khong thay doi gi)
   ========================================================= */
SELECT i.name AS TenIndex, i.type_desc AS LoaiIndex, i.is_unique AS Unique_, i.has_filter AS CoLoc,
       ds.name AS DataSpace, ds.type_desc AS LoaiDataSpace
FROM sys.indexes i
JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
WHERE i.object_id = OBJECT_ID(N'dbo.CHECKIN') AND i.index_id > 0
ORDER BY i.index_id;
IF EXISTS (SELECT 1 FROM dbo.CHECKIN WHERE TGVao < '2024-01-01')
    PRINT N'[LUU Y] Co check-in truoc 2024-01-01: se nam o partition 1 (khong co moc rieng).';
GO

/* =========================================================
   BUOC 1: TAO PARTITION FUNCTION PF_CheckIn_Monthly
   - Kieu du lieu: DATETIME2(0) (khop chinh xac kieu cua cot dbo.CHECKIN.TGVao).
   - Chien luoc: RANGE RIGHT (gia tri >= moc se roi vao partition ben phai).
   - 36 moc tu 2024-01-01 den 2026-12-01 => tao ra 37 partition:
       + Partition 1:  TGVao <  '2024-01-01 00:00:00'
       + Partition 2:  '2024-01-01' <= TGVao < '2024-02-01'
       + ...
       + Partition 36: '2026-11-01' <= TGVao < '2026-12-01'
       + Partition 37: TGVao >= '2026-12-01 00:00:00'
   ========================================================= */
IF NOT EXISTS (
    SELECT 1
    FROM sys.partition_functions
    WHERE name = N'PF_CheckIn_Monthly'
)
BEGIN
    CREATE PARTITION FUNCTION PF_CheckIn_Monthly (DATETIME2(0))
    AS RANGE RIGHT FOR VALUES (
        '2024-01-01', '2024-02-01', '2024-03-01', '2024-04-01', '2024-05-01', '2024-06-01',
        '2024-07-01', '2024-08-01', '2024-09-01', '2024-10-01', '2024-11-01', '2024-12-01',
        '2025-01-01', '2025-02-01', '2025-03-01', '2025-04-01', '2025-05-01', '2025-06-01',
        '2025-07-01', '2025-08-01', '2025-09-01', '2025-10-01', '2025-11-01', '2025-12-01',
        '2026-01-01', '2026-02-01', '2026-03-01', '2026-04-01', '2026-05-01', '2026-06-01',
        '2026-07-01', '2026-08-01', '2026-09-01', '2026-10-01', '2026-11-01', '2026-12-01'
    );
    PRINT N'[OK] Da tao PARTITION FUNCTION PF_CheckIn_Monthly.';
END
ELSE
BEGIN
    PRINT N'[SKIP] PARTITION FUNCTION PF_CheckIn_Monthly da ton tai.';
END;
GO

/* =========================================================
   BUOC 2: TAO PARTITION SCHEME PS_CheckIn_Monthly
   - Dung ALL TO ([PRIMARY]) de don gian hoa cai dat va chay duoc tren moi moi truong.
   - Ghi chu thuc te: Tren he thong production co nhieu o dia vat ly, co the tach
     thanh nhieu FILEGROUP (vd: FG_2024_01, FG_2024_02,...) de phan tan I/O va
     ho tro backup/restore tung phan (piecemeal backup).
   ========================================================= */
IF NOT EXISTS (
    SELECT 1
    FROM sys.partition_schemes
    WHERE name = N'PS_CheckIn_Monthly'
)
BEGIN
    CREATE PARTITION SCHEME PS_CheckIn_Monthly
    AS PARTITION PF_CheckIn_Monthly
    ALL TO ([PRIMARY]);
    PRINT N'[OK] Da tao PARTITION SCHEME PS_CheckIn_Monthly.';
END
ELSE
BEGIN
    PRINT N'[SKIP] PARTITION SCHEME PS_CheckIn_Monthly da ton tai.';
END;
GO

/* =========================================================
   BUOC 3 & 4: XU LY PK_CHECKIN, FK_DIEUCHINH_CHECKIN_CHECKIN
               VA TAO CLUSTERED INDEX TREN PS_CheckIn_Monthly(TGVao)
   ========================================================= */
BEGIN TRY
    BEGIN TRANSACTION;

    -- Buoc 3a: Neu PK_CHECKIN dang la CLUSTERED (hoac chua ton tai), can chuyen sang NONCLUSTERED
    IF EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'dbo.CHECKIN')
          AND name = N'PK_CHECKIN'
          AND type_desc = N'CLUSTERED'
    )
    OR NOT EXISTS (
        SELECT 1
        FROM sys.key_constraints
        WHERE parent_object_id = OBJECT_ID(N'dbo.CHECKIN')
          AND name = N'PK_CHECKIN'
    )
    BEGIN
        -- Drop FK dang tro toi dbo.CHECKIN(MaCheckIn) truoc khi drop PK_CHECKIN
        IF EXISTS (
            SELECT 1
            FROM sys.foreign_keys
            WHERE parent_object_id = OBJECT_ID(N'dbo.DIEUCHINH_CHECKIN')
              AND name = N'FK_DIEUCHINH_CHECKIN_CHECKIN'
        )
        BEGIN
            ALTER TABLE dbo.DIEUCHINH_CHECKIN
            DROP CONSTRAINT FK_DIEUCHINH_CHECKIN_CHECKIN;
            PRINT N'[OK] Da drop FK_DIEUCHINH_CHECKIN_CHECKIN.';
        END;

        -- Drop PK_CHECKIN cu (dang la CLUSTERED)
        IF EXISTS (
            SELECT 1
            FROM sys.key_constraints
            WHERE parent_object_id = OBJECT_ID(N'dbo.CHECKIN')
              AND name = N'PK_CHECKIN'
        )
        BEGIN
            ALTER TABLE dbo.CHECKIN
            DROP CONSTRAINT PK_CHECKIN;
            PRINT N'[OK] Da drop PK_CHECKIN (CLUSTERED).';
        END;

        -- Tao lai PK_CHECKIN dang NONCLUSTERED tren MaCheckIn (nam tren [PRIMARY])
        ALTER TABLE dbo.CHECKIN
        ADD CONSTRAINT PK_CHECKIN PRIMARY KEY NONCLUSTERED (MaCheckIn)
        ON [PRIMARY];
        PRINT N'[OK] Da tao lai PK_CHECKIN (NONCLUSTERED) tren [PRIMARY].';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] PK_CHECKIN da o dang NONCLUSTERED.';
    END;

    -- Buoc 4: Tao CLUSTERED INDEX tren (TGVao, MaCheckIn) gan vao PS_CheckIn_Monthly(TGVao)
    IF NOT EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'dbo.CHECKIN')
          AND name = N'CIX_CHECKIN_TGVao'
    )
    BEGIN
        CREATE CLUSTERED INDEX CIX_CHECKIN_TGVao
        ON dbo.CHECKIN (TGVao, MaCheckIn)
        ON PS_CheckIn_Monthly(TGVao);
        PRINT N'[OK] Da tao CLUSTERED INDEX CIX_CHECKIN_TGVao tren PS_CheckIn_Monthly(TGVao).';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] CLUSTERED INDEX CIX_CHECKIN_TGVao da ton tai.';
    END;

    -- Buoc 3b: Tao lai FK_DIEUCHINH_CHECKIN_CHECKIN neu chua ton tai
    IF NOT EXISTS (
        SELECT 1
        FROM sys.foreign_keys
        WHERE parent_object_id = OBJECT_ID(N'dbo.DIEUCHINH_CHECKIN')
          AND name = N'FK_DIEUCHINH_CHECKIN_CHECKIN'
    )
    BEGIN
        ALTER TABLE dbo.DIEUCHINH_CHECKIN
        ADD CONSTRAINT FK_DIEUCHINH_CHECKIN_CHECKIN
            FOREIGN KEY (MaCheckIn) REFERENCES dbo.CHECKIN(MaCheckIn);
        PRINT N'[OK] Da tao lai FK_DIEUCHINH_CHECKIN_CHECKIN.';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] FK_DIEUCHINH_CHECKIN_CHECKIN da ton tai.';
    END;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/* =========================================================
   BUOC 5: KIEM TRA NHANH SAU KHI CAI DAT
   - Kiem tra bang dbo.CHECKIN va cac index da nam tren PS_CheckIn_Monthly chua
   - Kiem tra tat ca FK lien quan den dbo.CHECKIN con du khong
   ========================================================= */
SELECT
    OBJECT_NAME(i.object_id) AS TenBang,
    i.name                   AS TenIndex,
    i.type_desc              AS LoaiIndex,
    ds.name                  AS DataSpace_Hoac_Scheme,
    ds.type_desc             AS LoaiDataSpace,
    COUNT(p.partition_id)    AS SoLuongPartition
FROM sys.indexes i
INNER JOIN sys.data_spaces ds ON i.data_space_id = ds.data_space_id
INNER JOIN sys.partitions p   ON i.object_id = p.object_id AND i.index_id = p.index_id
WHERE i.object_id = OBJECT_ID(N'dbo.CHECKIN')
GROUP BY OBJECT_NAME(i.object_id), i.name, i.type_desc, ds.name, ds.type_desc
ORDER BY i.type_desc;
GO

/* Canh bao: index phu (khac PK) bi aligned theo partition scheme. Index cua nhom Index duoc thiet ke de nam o [PRIMARY]
   (UX_CHECKIN_MaDK_Mo la UNIQUE khong chua TGVao nen khong the aligned; index dan dau bang MaDK neu aligned se phai do tung partition). */
IF EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
           WHERE i.object_id = OBJECT_ID(N'dbo.CHECKIN') AND i.type_desc = N'NONCLUSTERED'
             AND i.is_primary_key = 0 AND ds.type_desc = N'PARTITION_SCHEME')
    PRINT N'[CANH BAO] Co index phu tren CHECKIN dang aligned theo partition (xem bang tren, LoaiDataSpace = PARTITION_SCHEME). '
        + N'Kiem tra lai Phase do va can nhac tao lai index do voi ON [PRIMARY].';
ELSE
    PRINT N'[OK] Moi index phu tren CHECKIN nam o filegroup, khong aligned theo partition.';
GO

SELECT
    fk.name                               AS TenFK,
    OBJECT_NAME(fk.parent_object_id)      AS BangCon,
    OBJECT_NAME(fk.referenced_object_id)  AS BangCha,
    fk.is_disabled                        AS BiVoHieuHoa,
    fk.is_not_trusted                     AS KhongTinCay
FROM sys.foreign_keys fk
WHERE fk.parent_object_id = OBJECT_ID(N'dbo.CHECKIN')
   OR fk.referenced_object_id = OBJECT_ID(N'dbo.CHECKIN')
ORDER BY TenFK;
GO