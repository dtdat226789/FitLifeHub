/* =====================================================================
   FitLife Hub - Procedure bản TỐI ƯU của ứng dụng. CHỈ chạy trên FitLifeHub (không chạy trên FitLifeHub_Original),
   sau 01_app_chung.sql và 02_app_original.sql.

   Bản này KHÔNG tạo chỉ mục, bảng, hàm hay trigger nào và không phụ thuộc thiết kế của người khác:
   chỉ mục và partition lấy từ scripts_database/index và scripts_database/partition của nhóm.
   Giữ đúng tên procedure, tham số, cột kết quả và mã lỗi của bản Original (02) để ứng dụng gọi chung.

   Khác bản Original (02):
   - sp_CheckIn / sp_DatLichPT: khóa ứng dụng (sp_getapplock) chống check-in đúp và đặt trùng lịch khi nhiều
     yêu cầu đồng thời; kiểm tra trùng nằm BÊN TRONG khóa. sp_CheckIn còn tự đóng lượt check-in còn mở của
     ngày trước (UX_CHECKIN_MaDK_Mo chỉ cho phép một lượt mở trên mỗi MaDK).
   - sp_ThanhToanHoaDon: cập nhật điểm/chi tiêu/hạng TĂNG DẦN (CHITIEU_KY + LOYALTY), không quét lại hóa đơn cũ.
   - sp_BaoCao_DoanhThu: dùng HOADON.TongTien đã lưu (không cộng lại CT_HOADON cho từng hóa đơn).
   - sp_TinhHoaHong: tính theo chi nhánh nơi buổi tập diễn ra (LICHHEN_PT.MaCN, RB19), không theo chi nhánh hiện tại.
   sp_BaoCao_LapDayTheoGio dùng chung bản trong 01 ở cả hai CSDL (chênh lệch chỉ do chỉ mục/partition).
   Thời hạn gói (GOIDICHVU.ThoiHan) tính bằng THÁNG.
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- Chặn cài nhầm lên CSDL gốc: các batch bên dưới chỉ biên dịch, không tạo gì (SET NOEXEC được bật lại ở cuối file).
IF DB_NAME() LIKE N'%Original%'
BEGIN
    RAISERROR(N'03_app_optimized.sql chỉ chạy trên FitLifeHub, không chạy trên FitLifeHub_Original. Không có procedure nào được tạo.', 16, 1);
    SET NOEXEC ON;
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

    -- Các gói của hội viên: HOADON(MaHV) -> GOI_DANGKY(MaHD) (vài dòng nhờ chỉ mục)
    DECLARE @Goi TABLE (MaDK VARCHAR(20) PRIMARY KEY, NgayBatDau DATE, NgayHetHan DATE, MaDV VARCHAR(20), TrangThai NVARCHAR(30));
    INSERT @Goi
    SELECT g.MaDK, g.NgayBatDau, DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau), gd.MaDV, g.TrangThai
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

        -- Lượt đang mở trong ngày (chỉ xét các gói của chính hội viên)
        IF EXISTS (SELECT 1 FROM @Goi g JOIN dbo.CHECKIN c ON c.MaDK = g.MaDK
                   WHERE c.TGRa IS NULL AND c.TGVao >= @Ngay)
            THROW 50106, N'Hội viên còn lượt check-in chưa check-out.', 1;
        IF @MaDK IS NULL THROW 50105, N'Không có gói tập còn hiệu lực dùng được tại chi nhánh này.', 1;

        -- Lượt mở của NGÀY TRƯỚC mà hội viên quên check-out: tự đóng (TuDongDong = 1) vào giờ đóng cửa của chi nhánh
        -- (hoặc +1 phút nếu lượt vào sau giờ đóng cửa), vì UX_CHECKIN_MaDK_Mo chỉ cho phép một lượt mở trên mỗi MaDK.
        UPDATE c SET TGRa = CASE WHEN d.GioDong > c.TGVao THEN d.GioDong ELSE DATEADD(MINUTE, 1, c.TGVao) END,
                     TuDongDong = 1
        FROM @Goi g
        JOIN dbo.CHECKIN c ON c.MaDK = g.MaDK
        JOIN dbo.THIETBI tb2 ON tb2.MaTB = c.MaTB
        JOIN dbo.CHINHANH cn2 ON cn2.MaCN = tb2.MaCN
        CROSS APPLY (SELECT GioDong = DATEADD(SECOND, DATEDIFF(SECOND, 0, cn2.GioDongCua), CAST(CAST(c.TGVao AS DATE) AS DATETIME2(0)))) d
        WHERE c.TGRa IS NULL AND c.TGVao < @Ngay;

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
    JOIN dbo.CHECKIN c ON c.MaDK = g.MaDK AND c.TGRa IS NULL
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
   kiểm tra giao nhau BÊN TRONG khóa. Nếu CSDL có chỉ mục UNIQUE theo (MaNV, TGBatDau) thì lỗi 2601/2627
   được đổi thành 50205 (chốt chặn cuối ở mức dữ liệu).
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
              AND g.NgayBatDau <= @Ngay AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) > @Ngay;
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
   Chi tiêu quá 12 tháng được loại bởi tác vụ định kỳ hằng đêm (Giai đoạn 1, mục 2.6), không làm lúc thanh toán.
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

/* ============================ BÁO CÁO DOANH THU (vấn đề 3) ============================ */
-- Cùng kết quả với bản Original, nhưng dùng HOADON.TongTien đã lưu (= tổng CT_HOADON - GiamGia) thay vì cộng lại
-- CT_HOADON cho từng hóa đơn, và EXISTS thay cho JOIN THANHTOAN. Chi nhánh suy từ LICHSU_CONGTAC tại ngày lập.
-- RS: Ky, MaCN, TenCN, SoHoaDon, DoanhThu
CREATE OR ALTER PROCEDURE dbo.sp_BaoCao_DoanhThu
    @MaCN VARCHAR(20) = NULL, @TuNgay DATE, @DenNgay DATE, @KieuNhom VARCHAR(5) = 'THANG'
AS
BEGIN
    SET NOCOUNT ON;
    IF @TuNgay IS NULL OR @DenNgay IS NULL OR @TuNgay > @DenNgay THROW 50402, N'Khoảng thời gian không hợp lệ.', 1;
    IF @KieuNhom NOT IN ('NGAY', 'THANG', 'QUY', 'NAM') THROW 50403, N'Kiểu nhóm chỉ nhận NGAY, THANG, QUY, NAM.', 1;

    ;WITH x AS (
        SELECT ls.MaCN, hd.TongTien,
               Ky = CASE @KieuNhom WHEN 'NGAY'  THEN CONVERT(VARCHAR(10), hd.NgayLap, 23)
                                   WHEN 'THANG' THEN CONVERT(VARCHAR(7), hd.NgayLap, 23)
                                   WHEN 'QUY'   THEN CAST(YEAR(hd.NgayLap) AS VARCHAR(4)) + '-Q' + CAST(DATEPART(QUARTER, hd.NgayLap) AS VARCHAR(1))
                                   ELSE CAST(YEAR(hd.NgayLap) AS VARCHAR(4)) END
        FROM dbo.HOADON hd
        JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = hd.MaNV AND ls.TuNgay <= hd.NgayLap
                                  AND (ls.DenNgay IS NULL OR hd.NgayLap < ls.DenNgay)
        WHERE hd.NgayLap >= @TuNgay AND hd.NgayLap <= @DenNgay
          AND (@MaCN IS NULL OR ls.MaCN = @MaCN)
          AND EXISTS (SELECT 1 FROM dbo.THANHTOAN tt WHERE tt.MaHD = hd.MaHD AND tt.KetQua = N'Thành công'))
    SELECT x.Ky, x.MaCN, cn.TenCN, SoHoaDon = COUNT(*), DoanhThu = SUM(x.TongTien)
    FROM x JOIN dbo.CHINHANH cn ON cn.MaCN = x.MaCN
    GROUP BY x.Ky, x.MaCN, cn.TenCN
    ORDER BY x.Ky, x.MaCN
    OPTION (RECOMPILE);
END
GO

/* ============================ HOA HỒNG (vấn đề 5) ============================ */
/* Theo RB19: mỗi buổi "Đã hoàn thành" được tính cho chi nhánh nơi buổi tập DIỄN RA (LICHHEN_PT.MaCN), với mức
   hoa hồng có hiệu lực tại ngày tập. HLV điều chuyển giữa tháng có 2 dòng: chi nhánh cũ và mới
   (bản Original gán theo chi nhánh HIỆN TẠI nên sai).
   RS: MaNV, HoTen, MaCN, TenCN, SoBuoi, HoaHong */
CREATE OR ALTER PROCEDURE dbo.sp_TinhHoaHong @Nam INT, @Thang INT, @MaCN VARCHAR(20) = NULL AS
BEGIN
    SET NOCOUNT ON;
    IF @Thang NOT BETWEEN 1 AND 12 OR @Nam NOT BETWEEN 2000 AND 2100 THROW 50505, N'Tháng/năm không hợp lệ.', 1;
    DECLARE @Tu DATETIME2(0) = DATEFROMPARTS(@Nam, @Thang, 1);
    DECLARE @Den DATETIME2(0) = DATEADD(MONTH, 1, @Tu);

    SELECT lh.MaNV, nv.HoTen, MaCN = lh.MaCN, cn.TenCN, SoBuoi = COUNT(*), HoaHong = SUM(ISNULL(m.MucHoaHongBuoi, 0))
    FROM dbo.LICHHEN_PT lh
    JOIN dbo.NHANVIEN nv ON nv.MaNV = lh.MaNV
    JOIN dbo.CHINHANH cn ON cn.MaCN = lh.MaCN
    OUTER APPLY (SELECT TOP (1) l.MucHoaHongBuoi FROM dbo.LICHSU_LUONG l
                 WHERE l.MaNV = lh.MaNV AND l.NgayHieuLuc <= CAST(lh.TGBatDau AS DATE)
                 ORDER BY l.NgayHieuLuc DESC) m
    WHERE lh.TrangThai = N'Đã hoàn thành' AND lh.TGBatDau >= @Tu AND lh.TGBatDau < @Den
      AND (@MaCN IS NULL OR lh.MaCN = @MaCN)
    GROUP BY lh.MaNV, nv.HoTen, lh.MaCN, cn.TenCN
    ORDER BY lh.MaNV, lh.MaCN;
END
GO

SET NOEXEC OFF;   -- bật lại thực thi nếu đã bị tắt ở đầu file
GO