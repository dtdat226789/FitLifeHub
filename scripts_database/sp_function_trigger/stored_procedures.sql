/* =====================================================================
   FitLife Hub - Giai đoạn 2 - THIẾT KẾ VẬT LÝ (chỉ CSDL FitLifeHub)
   File 7_BangTongHop_Job.sql: bảng tổng hợp cho báo cáo (vấn đề 3, 5) và job định kỳ (vấn đề 3, 4).
   Chạy SAU 6_Function.sql. Lần đầu chạy sẽ tổng hợp toàn bộ dữ liệu đã nạp.

   Cách duy trì từng bảng (chọn theo tần suất ghi của bảng gốc):
   | Bảng tổng hợp     | Nguồn       | Duy trì bằng                       | Lý do                                     |
   |-------------------|-------------|------------------------------------|-------------------------------------------|
   | TH_DOANHTHU_NGAY  | HOADON,     | Trigger (8_Trigger.sql), tức thời  | Thanh toán vài nghìn/ngày, chịu được      |
   |                   | HOANTIEN    |                                    |                                           |
   | TH_BUOIDAY_THANG  | LICHHEN_PT  | Trigger (8_Trigger.sql), tức thời  | Chỉ đổi khi buổi tập hoàn thành           |
   | TH_LUOTVAO_GIO    | CHECKIN     | Job hằng đêm, KHÔNG dùng trigger   | Check-in 10.000 lượt/giờ cao điểm: trigger |
   |                   |             | + hôm nay tính trực tiếp           | sẽ tranh chấp khóa trên cùng dòng tổng hợp |

   QUY TẮC DOANH THU (theo báo cáo GĐ1: chỉ tính giao dịch thanh toán thành công, trừ các khoản đã hoàn):
     SoHoaDon = số hóa đơn có thanh toán thành công (TrangThai IN Đã thanh toán / Hoàn một phần / Hoàn toàn bộ)
     DoanhThu = SUM(TongTien) - SUM(SoTienHoan của phiếu hoàn "Đã duyệt"), gom theo NgayLap của hóa đơn
     và chi nhánh của nhân viên lập hóa đơn tại ngày lập.
   Hóa đơn hoàn toàn bộ vẫn được đếm trong SoHoaDon nhưng doanh thu ròng của nó = 0.
   Muốn đối chiếu với sp_BaoCao_DoanhThu thì procedure đó phải dùng cùng quy tắc.
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE [FitLifeHub];
GO

IF OBJECT_ID(N'dbo.TH_DOANHTHU_NGAY', N'U') IS NULL
    CREATE TABLE dbo.TH_DOANHTHU_NGAY (
        Ngay        DATE          NOT NULL,
        MaCN        VARCHAR(20)   NOT NULL,
        SoHoaDon    INT           NOT NULL,
        DoanhThu    DECIMAL(18,2) NOT NULL,
        CONSTRAINT PK_TH_DOANHTHU_NGAY PRIMARY KEY (Ngay, MaCN),
        CONSTRAINT FK_TH_DOANHTHU_NGAY_CHINHANH FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH (MaCN)
    );
IF OBJECT_ID(N'dbo.TH_LUOTVAO_GIO', N'U') IS NULL
    CREATE TABLE dbo.TH_LUOTVAO_GIO (
        MaCN        VARCHAR(20)   NOT NULL,
        Ngay        DATE          NOT NULL,
        Gio         TINYINT       NOT NULL,   -- 0..47: giờ vào (SoVao) / giờ ra làm tròn lên (SoRa) tính từ 0h ngày đó
        SoVao       INT           NOT NULL,   -- số lượt có TGVao trong [Gio:00, Gio+1:00)
        SoRa        INT           NOT NULL,   -- số lượt có TGRa trong (Gio-1:00, Gio:00]
        CONSTRAINT PK_TH_LUOTVAO_GIO PRIMARY KEY (MaCN, Ngay, Gio),
        CONSTRAINT FK_TH_LUOTVAO_GIO_CHINHANH FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH (MaCN)
    );
IF OBJECT_ID(N'dbo.TH_BUOIDAY_THANG', N'U') IS NULL
    CREATE TABLE dbo.TH_BUOIDAY_THANG (
        Thang       DATE          NOT NULL,   -- ngày đầu tháng
        MaNV        VARCHAR(20)   NOT NULL,
        MaCN        VARCHAR(20)   NOT NULL,   -- chi nhánh HLV công tác TẠI ngày dạy
        SoBuoi      INT           NOT NULL,
        TienHoaHong DECIMAL(18,2) NOT NULL,
        CONSTRAINT PK_TH_BUOIDAY_THANG PRIMARY KEY (Thang, MaNV, MaCN),
        CONSTRAINT FK_TH_BUOIDAY_THANG_NHANVIEN FOREIGN KEY (MaNV) REFERENCES dbo.NHANVIEN (MaNV),
        CONSTRAINT FK_TH_BUOIDAY_THANG_CHINHANH FOREIGN KEY (MaCN) REFERENCES dbo.CHINHANH (MaCN)
    );
-- Mốc đã tổng hợp: TH_LUOTVAO_GIO chứa đủ mọi ngày < DaTongHopDen
IF OBJECT_ID(N'dbo.TH_TRANGTHAI', N'U') IS NULL
    CREATE TABLE dbo.TH_TRANGTHAI (
        Bang          SYSNAME      NOT NULL CONSTRAINT PK_TH_TRANGTHAI PRIMARY KEY,
        DaTongHopDen  DATE         NOT NULL,
        CapNhatLuc    DATETIME2(0) NOT NULL
    );
GO

/* ---------- Làm mới (tính lại) từng bảng trong một khoảng ngày: dùng lần đầu hoặc khi sửa dữ liệu cũ ---------- */
CREATE OR ALTER PROCEDURE dbo.sp_TongHop_DoanhThu_LamMoi @TuNgay DATE = NULL, @DenNgay DATE = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @TuNgay = ISNULL(@TuNgay, '19000101'); SET @DenNgay = ISNULL(@DenNgay, '99991231');
    BEGIN TRAN;
        DELETE dbo.TH_DOANHTHU_NGAY WITH (TABLOCKX) WHERE Ngay BETWEEN @TuNgay AND @DenNgay;
        INSERT dbo.TH_DOANHTHU_NGAY (Ngay, MaCN, SoHoaDon, DoanhThu)
        SELECT hd.NgayLap, cn.MaCN, COUNT(*), SUM(hd.TongTien - ISNULL(hoan.SoTien, 0))
        FROM dbo.HOADON hd
        CROSS APPLY dbo.fn_ChiNhanhCuaNV(hd.MaNV, hd.NgayLap) cn
        OUTER APPLY (SELECT SoTien = SUM(ht.SoTienHoan) FROM dbo.HOANTIEN ht
                     WHERE ht.MaHD = hd.MaHD AND ht.TrangThaiDuyet = N'Đã duyệt') hoan
        WHERE hd.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')
          AND hd.NgayLap BETWEEN @TuNgay AND @DenNgay
        GROUP BY hd.NgayLap, cn.MaCN;
    COMMIT;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_TongHop_BuoiDay_LamMoi @TuThang DATE = NULL, @DenThang DATE = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @TuThang = ISNULL(@TuThang, '19000101'); SET @DenThang = ISNULL(@DenThang, '99991231');
    BEGIN TRAN;
        DELETE dbo.TH_BUOIDAY_THANG WITH (TABLOCKX) WHERE Thang BETWEEN @TuThang AND @DenThang;
        INSERT dbo.TH_BUOIDAY_THANG (Thang, MaNV, MaCN, SoBuoi, TienHoaHong)
        SELECT x.Thang, x.MaNV, x.MaCN, COUNT(*), SUM(x.Muc)
        FROM (SELECT Thang = DATEFROMPARTS(YEAR(lh.TGBatDau), MONTH(lh.TGBatDau), 1), lh.MaNV,
                     MaCN = ISNULL(cn.MaCN, lh.MaCN), Muc = ISNULL(m.MucHoaHongBuoi, 0)
              FROM dbo.LICHHEN_PT lh
              OUTER APPLY dbo.fn_ChiNhanhCuaNV(lh.MaNV, CAST(lh.TGBatDau AS DATE)) cn
              OUTER APPLY dbo.fn_MucHoaHong(lh.MaNV, CAST(lh.TGBatDau AS DATE)) m
              WHERE lh.TrangThai = N'Đã hoàn thành') x
        WHERE x.Thang BETWEEN @TuThang AND @DenThang
        GROUP BY x.Thang, x.MaNV, x.MaCN;
    COMMIT;
END
GO

/* Job hằng đêm (vấn đề 3): tổng hợp lượt vào/ra theo giờ cho các ngày đã kết thúc, từ mốc cũ đến hết hôm qua.
   Đọc CHECKIN theo khoảng TGVao nên chỉ chạm các partition của những ngày cần tổng hợp. */
CREATE OR ALTER PROCEDURE dbo.sp_TongHop_LuotVao_HangDem @DenNgay DATE = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @DenNgay = ISNULL(@DenNgay, CAST(SYSDATETIME() AS DATE));   -- tổng hợp các ngày < @DenNgay
    DECLARE @Tu DATE = (SELECT DaTongHopDen FROM dbo.TH_TRANGTHAI WHERE Bang = N'TH_LUOTVAO_GIO');
    IF @Tu IS NULL SET @Tu = ISNULL((SELECT CAST(MIN(TGVao) AS DATE) FROM dbo.CHECKIN), @DenNgay);
    IF @Tu >= @DenNgay RETURN;
    DECLARE @T0 DATETIME2(0) = @Tu, @T1 DATETIME2(0) = @DenNgay;

    BEGIN TRAN;
        DELETE dbo.TH_LUOTVAO_GIO WHERE Ngay >= @Tu AND Ngay < @DenNgay;
        ;WITH ci AS (
            SELECT tb.MaCN, Ngay = CAST(c.TGVao AS DATE), c.TGVao, c.TGRa
            FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB
            WHERE c.TGVao >= @T0 AND c.TGVao < @T1),
        su AS (
            SELECT MaCN, Ngay, Gio = DATEPART(HOUR, TGVao), Vao = 1, Ra = 0 FROM ci
            UNION ALL
            SELECT MaCN, Ngay, Gio = (DATEDIFF(SECOND, CAST(Ngay AS DATETIME2(0)), TGRa) + 3599) / 3600, 0, 1
            FROM ci WHERE TGRa IS NOT NULL AND TGRa < DATEADD(DAY, 2, CAST(Ngay AS DATETIME2(0))))
        INSERT dbo.TH_LUOTVAO_GIO (MaCN, Ngay, Gio, SoVao, SoRa)
        SELECT MaCN, Ngay, Gio, SUM(Vao), SUM(Ra) FROM su GROUP BY MaCN, Ngay, Gio;

        MERGE dbo.TH_TRANGTHAI t USING (SELECT Bang = N'TH_LUOTVAO_GIO') s ON t.Bang = s.Bang
        WHEN MATCHED THEN UPDATE SET DaTongHopDen = @DenNgay, CapNhatLuc = SYSDATETIME()
        WHEN NOT MATCHED THEN INSERT (Bang, DaTongHopDen, CapNhatLuc) VALUES (s.Bang, @DenNgay, SYSDATETIME());
    COMMIT;
END
GO

/* Job đầu tháng (vấn đề 4): chi tiêu của tháng vừa ra khỏi cửa sổ 12 tháng được trừ khỏi LOYALTY.TongChiTieu12T,
   rồi xét lại hạng. Chỉ đọc các dòng CHITIEU_KY của đúng 1 kỳ (IX_CHITIEU_KY_Ky), không quét lại hóa đơn.
   Thanh toán (sp_ThanhToanHoaDon) chỉ CỘNG dồn, nên in hóa đơn không phải chờ tính lại 12 tháng.
   CẢNH BÁO: dữ liệu mẫu có ngày chốt 2025-12-31 (không phải hôm nay). Mốc LOYALTY_KY được đặt theo kỳ mới nhất
   trong CHITIEU_KY. Nếu gọi sp_Loyalty_ChotKy / sp_Job_HangDem với ngày mặc định (GETDATE() = năm 2026)
   thì thủ tục sẽ lần lượt trừ cả 12 kỳ của năm 2025 và hạ hạng gần như toàn bộ hội viên.
   Khi thử trên dữ liệu mẫu, luôn truyền tháng tường minh, ví dụ EXEC dbo.sp_Loyalty_ChotKy @Thang = '2026-01-01'. */
IF OBJECT_ID(N'dbo.TH_TRANGTHAI', N'U') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM dbo.TH_TRANGTHAI WHERE Bang = N'LOYALTY_KY')
    INSERT dbo.TH_TRANGTHAI (Bang, DaTongHopDen, CapNhatLuc)
    SELECT N'LOYALTY_KY',
           ISNULL((SELECT MAX(Ky) FROM dbo.CHITIEU_KY), DATEFROMPARTS(YEAR(GETDATE()), MONTH(GETDATE()), 1)),
           SYSDATETIME();   -- mốc = kỳ mới nhất đã có dữ liệu (mẫu: 2025-12-01), không phải tháng hiện tại
GO
CREATE OR ALTER PROCEDURE dbo.sp_Loyalty_ChotKy @Thang DATE = NULL AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    SET @Thang = DATEFROMPARTS(YEAR(ISNULL(@Thang, GETDATE())), MONTH(ISNULL(@Thang, GETDATE())), 1);
    DECLARE @DaChot DATE = (SELECT DaTongHopDen FROM dbo.TH_TRANGTHAI WHERE Bang = N'LOYALTY_KY');
    DECLARE @Now DATETIME2(0) = SYSDATETIME();
    WHILE @DaChot < @Thang
    BEGIN
        SET @DaChot = DATEADD(MONTH, 1, @DaChot);
        DECLARE @KyHetHan DATE = DATEADD(MONTH, -12, @DaChot);   -- kỳ rơi khỏi cửa sổ 12 tháng
        BEGIN TRAN;
            DECLARE @DoiHang TABLE (MaHV VARCHAR(15), HangCu VARCHAR(20), HangMoi VARCHAR(20));
            DELETE @DoiHang;
            UPDATE l SET TongChiTieu12T = CASE WHEN l.TongChiTieu12T > k.SoTien THEN l.TongChiTieu12T - k.SoTien ELSE 0 END,
                         NgayCapNhat = @Now
            FROM dbo.LOYALTY l JOIN dbo.CHITIEU_KY k ON k.MaHV = l.MaHV AND k.Ky = @KyHetHan;

            UPDATE l SET MaHang = h.MaHang
            OUTPUT inserted.MaHV, deleted.MaHang, inserted.MaHang INTO @DoiHang
            FROM dbo.LOYALTY l JOIN dbo.CHITIEU_KY k ON k.MaHV = l.MaHV AND k.Ky = @KyHetHan
            CROSS APPLY dbo.fn_HangTheoChiTieu(l.TongChiTieu12T) h
            WHERE ISNULL(l.MaHang, '') <> h.MaHang;

            INSERT dbo.LICHSU_HANG (MaHV, ThoiDiem, HangCu, HangMoi)
            SELECT d.MaHV, @Now, d.HangCu, d.HangMoi FROM @DoiHang d
            WHERE NOT EXISTS (SELECT 1 FROM dbo.LICHSU_HANG x WHERE x.MaHV = d.MaHV AND x.ThoiDiem = @Now);

            UPDATE dbo.TH_TRANGTHAI SET DaTongHopDen = @DaChot, CapNhatLuc = @Now WHERE Bang = N'LOYALTY_KY';
        COMMIT;
        PRINT N'Chốt kỳ ' + CONVERT(CHAR(7), @DaChot, 23) + N': trừ chi tiêu kỳ ' + CONVERT(CHAR(7), @KyHetHan, 23);
    END
END
GO

/* Gói job hằng đêm: gọi từ SQL Server Agent hoặc Windows Task Scheduler (bản Express không có Agent):
   sqlcmd -S localhost -E -d FitLifeHub -Q "EXEC dbo.sp_Job_HangDem"
   (Xem cảnh báo ở sp_Loyalty_ChotKy trước khi chạy trên dữ liệu mẫu.) */
CREATE OR ALTER PROCEDURE dbo.sp_Job_HangDem AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.sp_TongHop_LuotVao_HangDem;
    EXEC dbo.sp_Loyalty_ChotKy;
    -- Nếu người phụ trách Partition bổ sung thủ tục thêm partition theo tháng (hiện chưa có), gọi thêm ở đây.
END
GO

/* ---------- Lần đầu: tổng hợp toàn bộ dữ liệu đã nạp ---------- */
IF NOT EXISTS (SELECT 1 FROM dbo.TH_DOANHTHU_NGAY) EXEC dbo.sp_TongHop_DoanhThu_LamMoi;
IF NOT EXISTS (SELECT 1 FROM dbo.TH_BUOIDAY_THANG) EXEC dbo.sp_TongHop_BuoiDay_LamMoi;
EXEC dbo.sp_TongHop_LuotVao_HangDem;
GO
SELECT Bang = 'TH_DOANHTHU_NGAY', SoDong = COUNT(*) FROM dbo.TH_DOANHTHU_NGAY
UNION ALL SELECT 'TH_LUOTVAO_GIO', COUNT(*) FROM dbo.TH_LUOTVAO_GIO
UNION ALL SELECT 'TH_BUOIDAY_THANG', COUNT(*) FROM dbo.TH_BUOIDAY_THANG;
GO