/* =====================================================================
   FitLife Hub - Procedure bản TỐI ƯU của ứng dụng, chạy trên FitLifeHub SAU database_optimized/4..8.
   KHÔNG thêm/sửa cột hay bảng nào của nhóm: dùng index, function, bảng tổng hợp và trigger
   của database_optimized/4..8, giữ cùng tên/tham số với bản Original (02_app_original.sql).
   Nếu sửa, giữ đúng tên procedure, tham số, cột kết quả và mã lỗi (docs/HOP_DONG_STORED_PROCEDURE.md).
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- Bản tối ưu dùng bảng tổng hợp, function và trigger của database_optimized/4..8. Báo lỗi rõ nếu chưa chạy.
IF OBJECT_ID(N'dbo.TH_DOANHTHU_NGAY', N'U') IS NULL OR OBJECT_ID(N'dbo.fn_ChiNhanhCuaNV') IS NULL
    THROW 50690, N'Chưa cài thiết kế vật lý: chạy database_optimized/4_Partition.sql đến 8_Trigger.sql trên FitLifeHub trước (hoặc chạy CaiDat_TatCa.bat).', 1;
GO

/* ============================ CHỈ MỤC ============================ */
-- Vấn đề 1: check-in. Hội viên -> hóa đơn -> gói -> lượt đang mở, mỗi bước là Index Seek
IF INDEXPROPERTY(OBJECT_ID('dbo.HOADON'), 'IX_HD_MaHV', 'IndexID') IS NULL
    CREATE INDEX IX_HD_MaHV ON dbo.HOADON(MaHV) INCLUDE (NgayLap, TongTien, TrangThai);
IF INDEXPROPERTY(OBJECT_ID('dbo.GOI_DANGKY'), 'IX_GOIDK_HD', 'IndexID') IS NULL
    CREATE INDEX IX_GOIDK_HD ON dbo.GOI_DANGKY(MaHD, STT) INCLUDE (NgayBatDau, SoBuoiPT, SoBuoiConLai, TrangThai);
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_DangMo', 'IndexID') IS NULL
    CREATE INDEX IX_CI_DangMo ON dbo.CHECKIN(MaDK) INCLUDE (TGVao) WHERE TGRa IS NULL;
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_MaDK_TG', 'IndexID') IS NULL
    CREATE INDEX IX_CI_MaDK_TG ON dbo.CHECKIN(MaDK, TGVao) INCLUDE (TGRa, MaTB, TuDongDong);
-- Báo cáo lấp đầy theo chi nhánh (qua thiết bị) và khung giờ
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_TB_TG', 'IndexID') IS NULL
    CREATE INDEX IX_CI_TB_TG ON dbo.CHECKIN(MaTB, TGVao) INCLUDE (TGRa);
-- Vấn đề 3: báo cáo doanh thu theo khoảng ngày
IF INDEXPROPERTY(OBJECT_ID('dbo.HOADON'), 'IX_HD_NgayLap', 'IndexID') IS NULL
    CREATE INDEX IX_HD_NgayLap ON dbo.HOADON(NgayLap) INCLUDE (MaNV, TongTien, TrangThai);
-- Vấn đề 2: lịch HLV / lịch hội viên
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_HLV_TG', 'IndexID') IS NULL
    CREATE INDEX IX_LH_HLV_TG ON dbo.LICHHEN_PT(MaNV, TGBatDau) INCLUDE (TGKetThuc, TrangThai, MaCN, MaDK);
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_MaDK', 'IndexID') IS NULL
    CREATE INDEX IX_LH_MaDK ON dbo.LICHHEN_PT(MaDK, TGBatDau) INCLUDE (TGKetThuc, TrangThai);
-- Vấn đề 5: hoa hồng chỉ đọc các buổi đã hoàn thành
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_HoanThanh', 'IndexID') IS NULL
    CREATE INDEX IX_LH_HoanThanh ON dbo.LICHHEN_PT(TGBatDau) INCLUDE (MaNV, MaCN) WHERE TrangThai = N'Đã hoàn thành';
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHSU_CONGTAC'), 'IX_LSCT_CN', 'IndexID') IS NULL
    CREATE INDEX IX_LSCT_CN ON dbo.LICHSU_CONGTAC(MaCN) INCLUDE (TuNgay, DenNgay);
-- Vấn đề 4: job trừ chi tiêu quá 12 tháng theo kỳ
IF INDEXPROPERTY(OBJECT_ID('dbo.CHITIEU_KY'), 'IX_CTK_Ky', 'IndexID') IS NULL
    CREATE INDEX IX_CTK_Ky ON dbo.CHITIEU_KY(Ky) INCLUDE (SoTien);
IF INDEXPROPERTY(OBJECT_ID('dbo.HOIVIEN'), 'IX_HV_HoTen', 'IndexID') IS NULL
    CREATE INDEX IX_HV_HoTen ON dbo.HOIVIEN(HoTen);
GO

-- Chốt chặn cuối chống trùng giờ bắt đầu của HLV. Chỉ tạo được khi dữ liệu hiện có không trùng.
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'UX_LH_HLV_KhungGio', 'IndexID') IS NULL
BEGIN
    DECLARE @Trung INT = (SELECT COUNT(*) FROM (SELECT MaNV, TGBatDau FROM dbo.LICHHEN_PT
                          WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
                          GROUP BY MaNV, TGBatDau HAVING COUNT(*) > 1) x);
    IF @Trung = 0
        EXEC (N'CREATE UNIQUE INDEX UX_LH_HLV_KhungGio ON dbo.LICHHEN_PT(MaNV, TGBatDau) WHERE TrangThai IN (N''Đã đặt'', N''Đã hoàn thành'');');
    ELSE
        PRINT N'CẢNH BÁO: dữ liệu có ' + CAST(@Trung AS NVARCHAR(10)) + N' cặp (HLV, giờ bắt đầu) bị trùng nên chưa tạo UX_LH_HLV_KhungGio. '
            + N'sp_DatLichPT vẫn chống trùng bằng sp_getapplock.';
END
GO

/* ============================ CHECK-IN / CHECK-OUT ============================ */
-- RS: MaCheckIn, TGVao, MaCN, TenCN, MaDK, GoiDung, NgayHetHan
CREATE OR ALTER PROCEDURE dbo.sp_CheckIn @MaHV VARCHAR(20), @MaTB VARCHAR(20), @ThoiDiem DATETIME2(0) = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @ThoiDiem = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @Ngay DATE = CAST(@ThoiDiem AS DATE), @Gio TIME(0) = CAST(@ThoiDiem AS TIME(0));
    DECLARE @TTHV NVARCHAR(30), @MaCN VARCHAR(20), @TTTB NVARCHAR(30), @Mo TIME(0), @Dong TIME(0), @TenCN NVARCHAR(100);

    SELECT @TTHV = TrangThai FROM dbo.HOIVIEN WHERE MaHV = @MaHV;
    IF @TTHV IS NULL THROW 50101, N'Mã hội viên không tồn tại.', 1;
    IF @TTHV <> N'Đang hoạt động' THROW 50102, N'Hội viên đang bị khóa hoặc ngừng hoạt động.', 1;

    SELECT @MaCN = tb.MaCN, @TTTB = tb.TrangThai, @Mo = cn.GioMoCua, @Dong = cn.GioDongCua, @TenCN = cn.TenCN
    FROM dbo.THIETBI tb JOIN dbo.CHINHANH cn ON cn.MaCN = tb.MaCN WHERE tb.MaTB = @MaTB;
    IF @MaCN IS NULL OR @TTTB NOT IN (N'Hoạt động', N'Đang hoạt động', N'Dang hoat dong')
        THROW 50103, N'Thiết bị kiểm soát không hợp lệ hoặc đang bảo trì.', 1;
    IF @Gio < @Mo OR @Gio >= @Dong THROW 50104, N'Ngoài giờ mở cửa của chi nhánh.', 1;

    -- Các gói của hội viên: IX_HD_MaHV -> IX_GOIDK_HD (vài dòng)
    DECLARE @Goi TABLE (MaDK VARCHAR(20) PRIMARY KEY, NgayBatDau DATE, NgayHetHan DATE, MaDV VARCHAR(20), TrangThai NVARCHAR(30));
    INSERT @Goi
    SELECT g.MaDK, g.NgayBatDau, DATEADD(DAY, gd.ThoiHan, g.NgayBatDau), gd.MaDV, g.TrangThai
    FROM dbo.HOADON hd
    JOIN dbo.GOI_DANGKY g ON g.MaHD = hd.MaHD
    JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
    JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
    WHERE hd.MaHV = @MaHV;

    DECLARE @MaDK VARCHAR(20), @HetHan DATE, @MaDV VARCHAR(20);
    SELECT TOP (1) @MaDK = g.MaDK, @HetHan = g.NgayHetHan, @MaDV = g.MaDV
    FROM @Goi g
    WHERE g.TrangThai = N'Đang hoạt động' AND g.NgayBatDau <= @Ngay AND g.NgayHetHan > @Ngay
      AND EXISTS (SELECT 1 FROM dbo.CHINHANH_DICHVU cd WHERE cd.MaCN = @MaCN AND cd.MaDV = g.MaDV)
    ORDER BY g.NgayHetHan;

    DECLARE @Ma VARCHAR(20);
    BEGIN TRAN;
        -- Khóa theo hội viên: hai lần quét thẻ cùng lúc không tạo hai lượt mở
        DECLARE @r INT, @Khoa NVARCHAR(100) = N'CI_' + @MaHV;
        EXEC @r = sp_getapplock @Resource = @Khoa, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 5000;
        IF @r < 0 THROW 50207, N'Hệ thống đang bận, vui lòng thử lại.', 1;

        -- Lượt đang mở trong ngày: filtered index IX_CI_DangMo chỉ chứa các lượt chưa check-out
        IF EXISTS (SELECT 1 FROM @Goi g JOIN dbo.CHECKIN c ON c.MaDK = g.MaDK
                   WHERE c.TGRa IS NULL AND c.TGVao >= @Ngay)
            THROW 50106, N'Hội viên còn lượt check-in chưa check-out.', 1;
        IF @MaDK IS NULL THROW 50105, N'Không có gói tập còn hiệu lực dùng được tại chi nhánh này.', 1;

        SET @Ma = 'CI' + RIGHT('000000000000' + CAST(NEXT VALUE FOR dbo.seq_App_CheckIn AS VARCHAR(18)), 12);
        INSERT dbo.CHECKIN(MaCheckIn, TGVao, TGRa, TuDongDong, MaDK, MaTB) VALUES (@Ma, @ThoiDiem, NULL, 0, @MaDK, @MaTB);
    COMMIT;

    SELECT MaCheckIn = @Ma, TGVao = @ThoiDiem, MaCN = @MaCN, TenCN = @TenCN, MaDK = @MaDK,
           GoiDung = (SELECT NhomDV FROM dbo.DICHVU WHERE MaDV = @MaDV), NgayHetHan = @HetHan;
END
GO

-- RS: MaCheckIn, TGVao, TGRa, SoPhut
CREATE OR ALTER PROCEDURE dbo.sp_CheckOut @MaHV VARCHAR(20), @ThoiDiem DATETIME2(0) = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @ThoiDiem = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @Ma VARCHAR(20), @Vao DATETIME2(0);
    SELECT TOP (1) @Ma = c.MaCheckIn, @Vao = c.TGVao
    FROM dbo.HOADON hd JOIN dbo.GOI_DANGKY g ON g.MaHD = hd.MaHD
    JOIN dbo.CHECKIN c WITH (INDEX(IX_CI_DangMo)) ON c.MaDK = g.MaDK AND c.TGRa IS NULL
    WHERE hd.MaHV = @MaHV AND c.TGVao >= CAST(@ThoiDiem AS DATE)
    ORDER BY c.TGVao DESC;
    IF @Ma IS NULL THROW 50111, N'Hội viên không có lượt check-in đang mở.', 1;
    IF @ThoiDiem <= @Vao THROW 50112, N'Thời gian ra phải sau thời gian vào.', 1;
    UPDATE dbo.CHECKIN SET TGRa = @ThoiDiem WHERE MaCheckIn = @Ma AND TGRa IS NULL;
    IF @@ROWCOUNT = 0 THROW 50111, N'Hội viên không có lượt check-in đang mở.', 1;
    SELECT MaCheckIn = @Ma, TGVao = @Vao, TGRa = @ThoiDiem, SoPhut = DATEDIFF(MINUTE, @Vao, @ThoiDiem);
END
GO

/* ============================ ĐẶT LỊCH PT ============================ */
/* Chống overbooking: khóa ứng dụng theo HLV rồi theo hội viên (luôn cùng thứ tự để tránh deadlock),
   kiểm tra giao nhau BÊN TRONG khóa; UX_LH_HLV_KhungGio (nếu tạo được) là chốt chặn cuối.
   @DelayMs > 0 chỉ dùng để demo. RS: MaLH, SoBuoiConLai */
CREATE OR ALTER PROCEDURE dbo.sp_DatLichPT
    @MaDK VARCHAR(20), @MaNV VARCHAR(20), @MaCN VARCHAR(20), @TGBatDau DATETIME2(0),
    @SoPhut INT = 60, @DelayMs INT = 0
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @TGKetThuc DATETIME2(0) = DATEADD(MINUTE, ISNULL(@SoPhut, 60), @TGBatDau);
    DECLARE @Ngay DATE = CAST(@TGBatDau AS DATE), @MaHV VARCHAR(15), @ConLai INT, @Ma VARCHAR(20);
    DECLARE @Delay CHAR(12) = CONVERT(CHAR(12), DATEADD(MILLISECOND, ISNULL(@DelayMs, 0), CAST('00:00' AS TIME(3))), 114);

    IF @TGBatDau IS NULL OR @TGBatDau <= SYSDATETIME() THROW 50204, N'Thời điểm buổi tập phải ở tương lai.', 1;
    IF ISNULL(@SoPhut, 0) NOT BETWEEN 30 AND 180 THROW 50204, N'Thời lượng buổi tập phải từ 30 đến 180 phút.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.CHINHANH WHERE MaCN = @MaCN AND CAST(@TGBatDau AS TIME) >= GioMoCua
                   AND CAST(@TGKetThuc AS TIME) <= GioDongCua AND CAST(@TGKetThuc AS DATE) = @Ngay)
        THROW 50204, N'Buổi tập phải nằm trong giờ mở cửa của chi nhánh.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.vw_App_HLV h JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = h.MaNV
                   WHERE h.MaNV = @MaNV AND ls.MaCN = @MaCN
                     AND ls.TuNgay <= @Ngay AND (ls.DenNgay IS NULL OR @Ngay < ls.DenNgay))
        THROW 50203, N'HLV không thuộc chi nhánh này vào ngày tập.', 1;

    BEGIN TRY
        BEGIN TRAN;
            SELECT @MaHV = hd.MaHV, @ConLai = g.SoBuoiConLai
            FROM dbo.GOI_DANGKY g WITH (UPDLOCK, HOLDLOCK)
            JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
            JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
            JOIN dbo.HOADON hd ON hd.MaHD = g.MaHD
            WHERE g.MaDK = @MaDK AND g.SoBuoiPT > 0 AND g.TrangThai = N'Đang hoạt động'
              AND g.NgayBatDau <= @Ngay AND DATEADD(DAY, gd.ThoiHan, g.NgayBatDau) > @Ngay;
            IF @MaHV IS NULL THROW 50201, N'Gói PT không tồn tại hoặc không còn hiệu lực vào ngày tập.', 1;
            IF @ConLai <= 0 THROW 50202, N'Gói PT đã hết buổi khả dụng.', 1;

            DECLARE @r INT, @KhoaHLV NVARCHAR(100) = N'PT_HLV_' + @MaNV, @KhoaHV NVARCHAR(100) = N'PT_HV_' + @MaHV;
            EXEC @r = sp_getapplock @Resource = @KhoaHLV, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            IF @r < 0 THROW 50207, N'Hệ thống đang bận, vui lòng thử lại.', 1;
            EXEC @r = sp_getapplock @Resource = @KhoaHV, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            IF @r < 0 THROW 50207, N'Hệ thống đang bận, vui lòng thử lại.', 1;

            IF EXISTS (SELECT 1 FROM dbo.LICHHEN_PT WHERE MaNV = @MaNV AND TrangThai <> N'Đã hủy'
                       AND TGBatDau < @TGKetThuc AND TGKetThuc > @TGBatDau)
                THROW 50205, N'Khung giờ này HLV đã có người đặt.', 1;
            IF EXISTS (SELECT 1 FROM dbo.HOADON hd JOIN dbo.GOI_DANGKY g ON g.MaHD = hd.MaHD
                       JOIN dbo.LICHHEN_PT lh ON lh.MaDK = g.MaDK
                       WHERE hd.MaHV = @MaHV AND lh.TrangThai <> N'Đã hủy'
                         AND lh.TGBatDau < @TGKetThuc AND lh.TGKetThuc > @TGBatDau)
                THROW 50206, N'Hội viên đã có lịch khác trùng khung giờ này.', 1;

            IF @DelayMs > 0 WAITFOR DELAY @Delay;

            SET @Ma = 'LH' + RIGHT('000000000000' + CAST(NEXT VALUE FOR dbo.seq_App_LichHen AS VARCHAR(18)), 12);
            INSERT dbo.LICHHEN_PT(MaLH, TGBatDau, TGKetThuc, TrangThai, LyDoHuy, TGHuy, DiemDanhGia, MaDK, MaCN, MaNV)
            VALUES (@Ma, @TGBatDau, @TGKetThuc, N'Đã đặt', NULL, NULL, NULL, @MaDK, @MaCN, @MaNV);
            UPDATE dbo.GOI_DANGKY SET SoBuoiConLai = SoBuoiConLai - 1 WHERE MaDK = @MaDK;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50205, N'Khung giờ này HLV đã có người đặt.', 1;
        THROW;
    END CATCH
    SELECT MaLH = @Ma, SoBuoiConLai = @ConLai - 1;
END
GO

/* ============================ THANH TOÁN ============================ */
/* Vấn đề 4: cập nhật điểm/chi tiêu/hạng TĂNG DẦN (CHITIEU_KY theo tháng + LOYALTY), không quét lại hóa đơn cũ.
   RS: MaHD, TongTien, DiemCong, DiemThuong, TongChiTieu12T, HangCu, HangMoi */
CREATE OR ALTER PROCEDURE dbo.sp_ThanhToanHoaDon @MaHD VARCHAR(20), @HinhThuc NVARCHAR(30), @MaGiaoDich VARCHAR(100) = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @MaHV VARCHAR(15), @Tong DECIMAL(18,2), @Diem INT = 0, @Ky DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @HangCu VARCHAR(20), @HangMoi VARCHAR(20), @DiemMoi INT, @TongMoi DECIMAL(18,2);

    BEGIN TRAN;
        EXEC dbo.sp__ThanhToan_KichHoat @MaHD, @HinhThuc, @MaGiaoDich;
        SELECT @MaHV = MaHV, @Tong = TongTien FROM dbo.HOADON WHERE MaHD = @MaHD;

        IF @MaHV IS NOT NULL
        BEGIN
            SET @Diem = FLOOR(@Tong / 100000);
            IF NOT EXISTS (SELECT 1 FROM dbo.LOYALTY WHERE MaHV = @MaHV)
                INSERT dbo.LOYALTY(MaHV, DiemThuong, TongChiTieu12T, NgayCapNhat, MaHang) VALUES (@MaHV, 0, 0, SYSDATETIME(), NULL);
            SELECT @HangCu = MaHang FROM dbo.LOYALTY WITH (UPDLOCK) WHERE MaHV = @MaHV;

            UPDATE dbo.CHITIEU_KY SET SoTien = SoTien + @Tong WHERE MaHV = @MaHV AND Ky = @Ky;
            IF @@ROWCOUNT = 0 INSERT dbo.CHITIEU_KY(MaHV, Ky, SoTien) VALUES (@MaHV, @Ky, @Tong);

            UPDATE dbo.LOYALTY SET DiemThuong = DiemThuong + @Diem, TongChiTieu12T = TongChiTieu12T + @Tong,
                                   NgayCapNhat = SYSDATETIME(),
                                   @DiemMoi = DiemThuong + @Diem, @TongMoi = TongChiTieu12T + @Tong
            WHERE MaHV = @MaHV;

            SELECT TOP (1) @HangMoi = MaHang FROM dbo.HANG WHERE NguongDuoi <= @TongMoi ORDER BY NguongDuoi DESC;
            IF @HangMoi IS NOT NULL AND ISNULL(@HangCu, '') <> @HangMoi
            BEGIN
                UPDATE dbo.LOYALTY SET MaHang = @HangMoi WHERE MaHV = @MaHV;
                INSERT dbo.LICHSU_HANG(MaHV, ThoiDiem, HangCu, HangMoi) VALUES (@MaHV, SYSDATETIME(), @HangCu, @HangMoi);
            END
        END
    COMMIT;
    SELECT MaHD = @MaHD, TongTien = @Tong, DiemCong = @Diem, DiemThuong = @DiemMoi, TongChiTieu12T = @TongMoi,
           HangCu = (SELECT TenHang FROM dbo.HANG WHERE MaHang = @HangCu),
           HangMoi = (SELECT TenHang FROM dbo.HANG WHERE MaHang = ISNULL(@HangMoi, @HangCu));
END
GO

/* ============================ BÁO CÁO (vấn đề 3) ============================ */
-- Doanh thu đọc từ bảng tổng hợp TH_DOANHTHU_NGAY (trigger trg_HOADON_TongHopDoanhThu cập nhật tức thời):
-- vài nghìn dòng thay vì quét HOADON + suy chi nhánh từ LICHSU_CONGTAC cho từng hóa đơn.
CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_DoanhThu
    @MaCN VARCHAR(20) = NULL, @TuNgay DATE, @DenNgay DATE, @KieuNhom VARCHAR(5) = 'THANG'
AS
BEGIN
    SET NOCOUNT ON;
    IF @TuNgay IS NULL OR @DenNgay IS NULL OR @TuNgay > @DenNgay THROW 50402, N'Khoảng thời gian không hợp lệ.', 1;
    IF @KieuNhom NOT IN ('NGAY', 'THANG', 'QUY', 'NAM') THROW 50403, N'Kiểu nhóm chỉ nhận NGAY, THANG, QUY, NAM.', 1;

    ;WITH x AS (
        SELECT t.MaCN, t.SoHoaDon, t.DoanhThu,
               Ky = CASE @KieuNhom WHEN 'NGAY'  THEN CONVERT(VARCHAR(10), t.Ngay, 23)
                                   WHEN 'THANG' THEN CONVERT(VARCHAR(7), t.Ngay, 23)
                                   WHEN 'QUY'   THEN CAST(YEAR(t.Ngay) AS VARCHAR(4)) + '-Q' + CAST(DATEPART(QUARTER, t.Ngay) AS VARCHAR(1))
                                   ELSE CAST(YEAR(t.Ngay) AS VARCHAR(4)) END
        FROM dbo.TH_DOANHTHU_NGAY t
        WHERE t.Ngay >= @TuNgay AND t.Ngay <= @DenNgay AND (@MaCN IS NULL OR t.MaCN = @MaCN))
    SELECT x.Ky, x.MaCN, cn.TenCN, SoHoaDon = SUM(x.SoHoaDon), DoanhThu = SUM(x.DoanhThu)
    FROM x JOIN dbo.CHINHANH cn ON cn.MaCN = x.MaCN
    GROUP BY x.Ky, x.MaCN, cn.TenCN
    HAVING SUM(x.SoHoaDon) > 0
    ORDER BY x.Ky, x.MaCN
    OPTION (RECOMPILE);
END
GO

-- Lấp đầy theo giờ: ngày đã tổng hợp (job hằng đêm) đọc TH_LUOTVAO_GIO; hôm nay (chưa tổng hợp) tính trực tiếp
-- trên CHECKIN, nhờ partition theo tháng + IX_CI_TB_TG chỉ đọc lượt của 1 ngày, 1 chi nhánh.
CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_LapDayTheoGio @MaCN VARCHAR(20), @Ngay DATE AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @SucChua INT = (SELECT SucChua FROM dbo.CHINHANH WHERE MaCN = @MaCN);
    IF @SucChua IS NULL THROW 50401, N'Không tìm thấy chi nhánh.', 1;
    DECLARE @Moc DATE = (SELECT DaTongHopDen FROM dbo.TH_TRANGTHAI WHERE Bang = N'TH_LUOTVAO_GIO');
    DECLARE @D0 DATETIME2(0) = @Ngay, @D1 DATETIME2(0) = DATEADD(DAY, 1, CAST(@Ngay AS DATETIME2(0)));
    DECLARE @g TABLE (Gio INT PRIMARY KEY, SoVao INT NOT NULL, SoRa INT NOT NULL);

    IF @Moc IS NOT NULL AND @Ngay < @Moc
        INSERT @g SELECT Gio, SoVao, SoRa FROM dbo.TH_LUOTVAO_GIO WHERE MaCN = @MaCN AND Ngay = @Ngay;
    ELSE
        INSERT @g
        SELECT Gio, SUM(Vao), SUM(Ra) FROM (
            SELECT Gio = DATEPART(HOUR, c.TGVao), Vao = 1, Ra = 0
            FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB
            WHERE tb.MaCN = @MaCN AND c.TGVao >= @D0 AND c.TGVao < @D1
            UNION ALL
            SELECT (DATEDIFF(SECOND, @D0, c.TGRa) + 3599) / 3600, 0, 1
            FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB
            WHERE tb.MaCN = @MaCN AND c.TGVao >= @D0 AND c.TGVao < @D1 AND c.TGRa IS NOT NULL) s
        GROUP BY Gio;

    -- Số người có mặt trong khung [h, h+1) = số lượt vào trước h+1 - số lượt đã ra trước hoặc đúng h
    ;WITH gio AS (SELECT TOP (48) Gio = CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) FROM sys.all_objects),
    k AS (SELECT gio.Gio, SoVao = ISNULL(g.SoVao, 0),
                 LuyKeVao = SUM(ISNULL(g.SoVao, 0)) OVER (ORDER BY gio.Gio ROWS UNBOUNDED PRECEDING),
                 LuyKeRa  = SUM(ISNULL(g.SoRa, 0))  OVER (ORDER BY gio.Gio ROWS UNBOUNDED PRECEDING)
          FROM gio LEFT JOIN @g g ON g.Gio = gio.Gio)
    SELECT Gio, KhungGio = RIGHT('0' + CAST(Gio AS VARCHAR), 2) + ':00-' + RIGHT('0' + CAST(Gio + 1 AS VARCHAR), 2) + ':00',
           SoLuotVao = SoVao, SoCoMat = LuyKeVao - LuyKeRa, SucChua = @SucChua,
           TyLeLapDay = CAST(100.0 * (LuyKeVao - LuyKeRa) / @SucChua AS DECIMAL(5,1))
    FROM k WHERE Gio BETWEEN 5 AND 22 ORDER BY Gio;
END
GO

/* ============================ HOA HỒNG (vấn đề 5) ============================ */
/* Đọc TH_BUOIDAY_THANG: trigger trg_LICHHEN_PT_TongHopHoaHong ghi nhận mỗi buổi hoàn thành vào đúng
   chi nhánh HLV công tác TẠI ngày dạy (fn_ChiNhanhCuaNV trên LICHSU_CONGTAC) với mức hoa hồng có hiệu lực
   tại ngày đó (fn_MucHoaHong trên LICHSU_LUONG). HLV điều chuyển giữa tháng có 2 dòng: chi nhánh cũ và mới.
   RS: MaNV, HoTen, MaCN, TenCN, SoBuoi, HoaHong */
CREATE OR ALTER PROCEDURE dbo.sp_TinhHoaHong @Nam INT, @Thang INT, @MaCN VARCHAR(20) = NULL AS
BEGIN
    SET NOCOUNT ON;
    IF @Thang NOT BETWEEN 1 AND 12 OR @Nam NOT BETWEEN 2000 AND 2100 THROW 50505, N'Tháng/năm không hợp lệ.', 1;
    DECLARE @Ky DATE = DATEFROMPARTS(@Nam, @Thang, 1);
    SELECT t.MaNV, nv.HoTen, t.MaCN, cn.TenCN, t.SoBuoi, HoaHong = t.TienHoaHong
    FROM dbo.TH_BUOIDAY_THANG t
    JOIN dbo.NHANVIEN nv ON nv.MaNV = t.MaNV
    JOIN dbo.CHINHANH cn ON cn.MaCN = t.MaCN
    WHERE t.Thang = @Ky AND t.SoBuoi > 0 AND (@MaCN IS NULL OR t.MaCN = @MaCN)
    ORDER BY t.MaNV, t.MaCN;
END
GO
