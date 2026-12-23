/* =====================================================================
   FitLife Hub - Giai đoạn 2 - THIẾT KẾ VẬT LÝ (chỉ CSDL FitLifeHub)
   File 8_Trigger.sql: trigger duy trì bảng tổng hợp và ràng buộc nghiệp vụ mà CHECK/FK không diễn tả được.
   Chạy SAU 7_BangTongHop_Job.sql (và sau khi đã nạp dữ liệu, để lần nạp hàng loạt không kích hoạt trigger).
   Mã lỗi THROW giữ đúng quy ước của app (docs/HOP_DONG_STORED_PROCEDURE.md).
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE [FitLifeHub];
GO

/* ---------- Vấn đề 3: doanh thu theo ngày/chi nhánh cập nhật ngay khi hóa đơn được thanh toán ----------
   Chỉ cộng/trừ phần chênh lệch (delta) của các hóa đơn đã thu tiền thành công ("Đã thanh toán", "Hoàn một phần",
   "Hoàn toàn bộ") trước/sau thay đổi. Phần đã hoàn được trừ riêng bởi trg_HOANTIEN_TongHopDoanhThu bên dưới,
   nên doanh thu = TongTien - tiền hoàn đã duyệt (đúng quy tắc báo cáo GĐ1). */
CREATE OR ALTER TRIGGER dbo.trg_HOADON_TongHopDoanhThu ON dbo.HOADON
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    IF EXISTS (SELECT 1 FROM inserted) AND EXISTS (SELECT 1 FROM deleted)
       AND NOT (UPDATE(TrangThai) OR UPDATE(TongTien) OR UPDATE(NgayLap) OR UPDATE(MaNV)) RETURN;

    ;WITH d AS (
        SELECT i.NgayLap, cn.MaCN, So = 1, Tien = i.TongTien
        FROM inserted i CROSS APPLY dbo.fn_ChiNhanhCuaNV(i.MaNV, i.NgayLap) cn
        WHERE i.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')
        UNION ALL
        SELECT o.NgayLap, cn.MaCN, -1, -o.TongTien
        FROM deleted o CROSS APPLY dbo.fn_ChiNhanhCuaNV(o.MaNV, o.NgayLap) cn
        WHERE o.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')),
    g AS (SELECT NgayLap, MaCN, So = SUM(So), Tien = SUM(Tien) FROM d GROUP BY NgayLap, MaCN
          HAVING SUM(So) <> 0 OR SUM(Tien) <> 0)
    MERGE dbo.TH_DOANHTHU_NGAY WITH (HOLDLOCK) AS t
    USING g ON t.Ngay = g.NgayLap AND t.MaCN = g.MaCN
    WHEN MATCHED THEN UPDATE SET SoHoaDon = t.SoHoaDon + g.So, DoanhThu = t.DoanhThu + g.Tien
    WHEN NOT MATCHED THEN INSERT (Ngay, MaCN, SoHoaDon, DoanhThu) VALUES (g.NgayLap, g.MaCN, g.So, g.Tien);
END
GO

/* ---------- Vấn đề 3: trừ tiền hoàn đã duyệt khỏi doanh thu của ngày lập hóa đơn ----------
   Phiếu hoàn chỉ tính khi TrangThaiDuyet = 'Đã duyệt'; delta = (sau) - (trước) nên duyệt/đổi/xóa phiếu đều đúng.
   Không đổi SoHoaDon (hóa đơn vẫn đã được thanh toán thành công). */
CREATE OR ALTER TRIGGER dbo.trg_HOANTIEN_TongHopDoanhThu ON dbo.HOANTIEN
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted WHERE TrangThaiDuyet = N'Đã duyệt')
       AND NOT EXISTS (SELECT 1 FROM deleted WHERE TrangThaiDuyet = N'Đã duyệt') RETURN;

    ;WITH d AS (
        SELECT i.MaHD, Tien = -i.SoTienHoan FROM inserted i WHERE i.TrangThaiDuyet = N'Đã duyệt'
        UNION ALL
        SELECT o.MaHD, o.SoTienHoan FROM deleted o WHERE o.TrangThaiDuyet = N'Đã duyệt'),
    x AS (
        SELECT hd.NgayLap, cn.MaCN, Tien = SUM(d.Tien)
        FROM d JOIN dbo.HOADON hd ON hd.MaHD = d.MaHD
        CROSS APPLY dbo.fn_ChiNhanhCuaNV(hd.MaNV, hd.NgayLap) cn
        GROUP BY hd.NgayLap, cn.MaCN HAVING SUM(d.Tien) <> 0)
    MERGE dbo.TH_DOANHTHU_NGAY WITH (HOLDLOCK) AS t
    USING x ON t.Ngay = x.NgayLap AND t.MaCN = x.MaCN
    WHEN MATCHED THEN UPDATE SET DoanhThu = t.DoanhThu + x.Tien
    WHEN NOT MATCHED THEN INSERT (Ngay, MaCN, SoHoaDon, DoanhThu) VALUES (x.NgayLap, x.MaCN, 0, x.Tien);
END
GO

/* ---------- Vấn đề 2: chống trùng lịch HLV ở mức dữ liệu (chốt chặn cuối, kể cả khi ai đó INSERT thẳng) ----------
   sp_DatLichPT đã khóa theo HLV bằng sp_getapplock; trigger lấy CÙNG khóa (cùng giao dịch thì được cấp ngay),
   nên hai giao dịch ghi lịch cho cùng HLV luôn chạy nối tiếp và giao dịch sau nhìn thấy lịch của giao dịch trước. */
CREATE OR ALTER TRIGGER dbo.trg_LICHHEN_PT_KhongTrungLich ON dbo.LICHHEN_PT
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @CanKiem TABLE (MaLH VARCHAR(20) PRIMARY KEY, MaNV VARCHAR(20), MaCN VARCHAR(20), TGBatDau DATETIME2(0), TGKetThuc DATETIME2(0), DoiCho BIT);
    INSERT @CanKiem
    SELECT i.MaLH, i.MaNV, i.MaCN, i.TGBatDau, i.TGKetThuc,
           CASE WHEN o.MaLH IS NULL OR o.MaNV <> i.MaNV OR o.MaCN <> i.MaCN OR o.TGBatDau <> i.TGBatDau THEN 1 ELSE 0 END
    FROM inserted i LEFT JOIN deleted o ON o.MaLH = i.MaLH
    WHERE i.TrangThai <> N'Đã hủy'
      AND (o.MaLH IS NULL OR o.MaNV <> i.MaNV OR o.TGBatDau <> i.TGBatDau OR o.TGKetThuc <> i.TGKetThuc
           OR o.MaCN <> i.MaCN OR o.TrangThai = N'Đã hủy');
    IF NOT EXISTS (SELECT 1 FROM @CanKiem) RETURN;

    DECLARE @NV VARCHAR(20), @r INT, @Khoa NVARCHAR(100);
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT MaNV FROM @CanKiem ORDER BY MaNV;
    OPEN c; FETCH NEXT FROM c INTO @NV;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Khoa = N'PT_HLV_' + @NV;
        EXEC @r = sp_getapplock @Resource = @Khoa, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @r < 0 THROW 50207, N'Hệ thống đang bận, vui lòng thử lại.', 1;
        FETCH NEXT FROM c INTO @NV;
    END
    CLOSE c; DEALLOCATE c;

    IF EXISTS (SELECT 1 FROM @CanKiem k JOIN dbo.LICHHEN_PT x
                 ON x.MaNV = k.MaNV AND x.MaLH <> k.MaLH AND x.TrangThai <> N'Đã hủy'
                AND x.TGBatDau < k.TGKetThuc AND x.TGKetThuc > k.TGBatDau)
        THROW 50205, N'Khung giờ này HLV đã có người đặt.', 1;

    -- Vấn đề 5: buổi tập phải ở chi nhánh HLV đang công tác vào ngày tập (chỉ kiểm khi tạo mới / đổi HLV, chi nhánh, giờ)
    IF EXISTS (SELECT 1 FROM @CanKiem k
               WHERE k.DoiCho = 1
                 AND NOT EXISTS (SELECT 1 FROM dbo.fn_ChiNhanhCuaNV(k.MaNV, CAST(k.TGBatDau AS DATE)) cn WHERE cn.MaCN = k.MaCN))
        THROW 50203, N'HLV không thuộc chi nhánh này vào ngày tập.', 1;
END
GO

/* ---------- Vấn đề 5: số buổi dạy và hoa hồng theo tháng, theo chi nhánh HLV công tác TẠI ngày dạy ----------
   Cập nhật khi buổi tập chuyển sang/ra khỏi trạng thái "Đã hoàn thành". */
CREATE OR ALTER TRIGGER dbo.trg_LICHHEN_PT_TongHopHoaHong ON dbo.LICHHEN_PT
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted WHERE TrangThai = N'Đã hoàn thành')
       AND NOT EXISTS (SELECT 1 FROM deleted WHERE TrangThai = N'Đã hoàn thành') RETURN;

    ;WITH d AS (
        SELECT lh.MaNV, lh.TGBatDau, lh.MaCN, So = 1 FROM inserted lh WHERE lh.TrangThai = N'Đã hoàn thành'
        UNION ALL
        SELECT lh.MaNV, lh.TGBatDau, lh.MaCN, -1 FROM deleted lh WHERE lh.TrangThai = N'Đã hoàn thành'),
    x AS (
        SELECT Thang = DATEFROMPARTS(YEAR(d.TGBatDau), MONTH(d.TGBatDau), 1), d.MaNV,
               MaCN = ISNULL(cn.MaCN, d.MaCN), d.So, Tien = d.So * ISNULL(m.MucHoaHongBuoi, 0)
        FROM d
        OUTER APPLY dbo.fn_ChiNhanhCuaNV(d.MaNV, CAST(d.TGBatDau AS DATE)) cn
        OUTER APPLY dbo.fn_MucHoaHong(d.MaNV, CAST(d.TGBatDau AS DATE)) m),
    g AS (SELECT Thang, MaNV, MaCN, So = SUM(So), Tien = SUM(Tien) FROM x GROUP BY Thang, MaNV, MaCN HAVING SUM(So) <> 0)
    MERGE dbo.TH_BUOIDAY_THANG WITH (HOLDLOCK) AS t
    USING g ON t.Thang = g.Thang AND t.MaNV = g.MaNV AND t.MaCN = g.MaCN
    WHEN MATCHED THEN UPDATE SET SoBuoi = t.SoBuoi + g.So, TienHoaHong = t.TienHoaHong + g.Tien
    WHEN NOT MATCHED THEN INSERT (Thang, MaNV, MaCN, SoBuoi, TienHoaHong) VALUES (g.Thang, g.MaNV, g.MaCN, g.So, g.Tien);
END
GO

/* ---------- Vấn đề 5: các giai đoạn công tác của một nhân viên không được chồng lấn ----------
   Giai đoạn là nửa khoảng [TuNgay, DenNgay); DenNgay NULL = đang công tác. Kết hợp UX_LICHSU_CONGTAC_DangHieuLuc (2_Create_Indexes.sql)
   bảo đảm tại mỗi ngày nhân viên thuộc đúng 1 chi nhánh, nên fn_ChiNhanhCuaNV luôn trả tối đa 1 dòng đúng. */
CREATE OR ALTER TRIGGER dbo.trg_LICHSU_CONGTAC_KhongChongLan ON dbo.LICHSU_CONGTAC
AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM (SELECT DISTINCT MaNV FROM inserted) i
               JOIN dbo.LICHSU_CONGTAC a ON a.MaNV = i.MaNV
               JOIN dbo.LICHSU_CONGTAC b ON b.MaNV = a.MaNV AND b.TuNgay > a.TuNgay
               WHERE b.TuNgay < ISNULL(a.DenNgay, '99991231'))
        THROW 50506, N'Các giai đoạn công tác của nhân viên bị chồng lấn thời gian.', 1;
END
GO
PRINT N'Đã tạo trigger cho FitLifeHub.';
GO