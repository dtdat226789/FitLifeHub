/* =====================================================================
   FitLife Hub - Giai đoạn 2 - THIẾT KẾ VẬT LÝ (chỉ CSDL FitLifeHub)
   File 5_Index.sql: chỉ mục cho các truy vấn tần suất cao và báo cáo.
   Chạy SAU khi nạp dữ liệu (tạo index trên bảng đã có dữ liệu nhanh hơn nạp vào bảng đã có index).
   Chạy lại nhiều lần được (index đã có thì bỏ qua).

   Tên index trùng với app/db-nhom/03_app_optimized.sql để không bị tạo hai lần.
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE [FitLifeHub];
GO

/* ---------- Vấn đề 1: xác thực check-in (< 50 ms) ----------
   Đường đi: HOIVIEN -> HOADON (MaHV) -> GOI_DANGKY (MaHD, STT) -> CT_HOADON (PK) -> GOIDICHVU (PK)
   -> CHECKIN lượt đang mở. Mỗi bước là Index Seek trên vài dòng, không quét bảng.            */
IF INDEXPROPERTY(OBJECT_ID('dbo.HOADON'), 'IX_HD_MaHV', 'IndexID') IS NULL
    CREATE INDEX IX_HD_MaHV ON dbo.HOADON (MaHV) INCLUDE (NgayLap, TongTien, TrangThai);
IF INDEXPROPERTY(OBJECT_ID('dbo.GOI_DANGKY'), 'IX_GOIDK_HD', 'IndexID') IS NULL
    CREATE INDEX IX_GOIDK_HD ON dbo.GOI_DANGKY (MaHD, STT) INCLUDE (NgayBatDau, SoBuoiPT, SoBuoiConLai, TrangThai);
-- Filtered index: chỉ chứa lượt chưa check-out (vài trăm dòng thay vì cả triệu)
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_DangMo', 'IndexID') IS NULL
    CREATE INDEX IX_CI_DangMo ON dbo.CHECKIN (MaDK) INCLUDE (TGVao) WHERE TGRa IS NULL;
-- Lịch sử tập của hội viên theo gói
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_MaDK_TG', 'IndexID') IS NULL
    CREATE INDEX IX_CI_MaDK_TG ON dbo.CHECKIN (MaDK, TGVao) INCLUDE (TGRa, MaTB, TuDongDong);

/* ---------- Vấn đề 3: báo cáo lấp đầy / doanh thu ---------- */
IF INDEXPROPERTY(OBJECT_ID('dbo.CHECKIN'), 'IX_CI_TB_TG', 'IndexID') IS NULL
    CREATE INDEX IX_CI_TB_TG ON dbo.CHECKIN (MaTB, TGVao) INCLUDE (TGRa);
IF INDEXPROPERTY(OBJECT_ID('dbo.THIETBI'), 'IX_TB_MaCN', 'IndexID') IS NULL
    CREATE INDEX IX_TB_MaCN ON dbo.THIETBI (MaCN) INCLUDE (TrangThai);
IF INDEXPROPERTY(OBJECT_ID('dbo.HOADON'), 'IX_HD_NgayLap', 'IndexID') IS NULL
    CREATE INDEX IX_HD_NgayLap ON dbo.HOADON (NgayLap) INCLUDE (MaNV, TongTien, TrangThai);
-- Gói bán chạy / doanh thu theo gói
IF INDEXPROPERTY(OBJECT_ID('dbo.CT_HOADON'), 'IX_CTHD_MaGoi', 'IndexID') IS NULL
    CREATE INDEX IX_CTHD_MaGoi ON dbo.CT_HOADON (MaGoi) INCLUDE (SoLuong, DonGia) WHERE MaGoi IS NOT NULL;
IF INDEXPROPERTY(OBJECT_ID('dbo.CT_HOADON'), 'IX_CTHD_MaSP', 'IndexID') IS NULL
    CREATE INDEX IX_CTHD_MaSP ON dbo.CT_HOADON (MaSP) INCLUDE (SoLuong, DonGia) WHERE MaSP IS NOT NULL;

/* ---------- Vấn đề 2: lịch HLV, chống trùng lịch ---------- */
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_HLV_TG', 'IndexID') IS NULL
    CREATE INDEX IX_LH_HLV_TG ON dbo.LICHHEN_PT (MaNV, TGBatDau) INCLUDE (TGKetThuc, TrangThai, MaCN, MaDK);
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_MaDK', 'IndexID') IS NULL
    CREATE INDEX IX_LH_MaDK ON dbo.LICHHEN_PT (MaDK, TGBatDau) INCLUDE (TGKetThuc, TrangThai);
GO
-- Chốt chặn cuối ở mức dữ liệu: một HLV không có 2 lịch (chưa hủy) cùng giờ bắt đầu.
-- Lịch giao nhau một phần do trigger trg_LICHHEN_PT_KhongTrungLich (8_Trigger.sql) chặn.
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'UX_LH_HLV_KhungGio', 'IndexID') IS NULL
BEGIN
    DECLARE @Trung INT = (SELECT COUNT(*) FROM (SELECT MaNV, TGBatDau FROM dbo.LICHHEN_PT
                          WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
                          GROUP BY MaNV, TGBatDau HAVING COUNT(*) > 1) x);
    IF @Trung = 0
        EXEC (N'CREATE UNIQUE INDEX UX_LH_HLV_KhungGio ON dbo.LICHHEN_PT (MaNV, TGBatDau) WHERE TrangThai IN (N''Đã đặt'', N''Đã hoàn thành'');');
    ELSE
        PRINT N'CẢNH BÁO: dữ liệu có ' + CAST(@Trung AS NVARCHAR(10)) + N' cặp (HLV, giờ bắt đầu) trùng nên chưa tạo UX_LH_HLV_KhungGio.';
END
GO

/* ---------- Vấn đề 5: lịch sử công tác, hoa hồng ---------- */
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHHEN_PT'), 'IX_LH_HoanThanh', 'IndexID') IS NULL
    CREATE INDEX IX_LH_HoanThanh ON dbo.LICHHEN_PT (TGBatDau) INCLUDE (MaNV, MaCN) WHERE TrangThai = N'Đã hoàn thành';
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHSU_CONGTAC'), 'IX_LSCT_CN', 'IndexID') IS NULL
    CREATE INDEX IX_LSCT_CN ON dbo.LICHSU_CONGTAC (MaCN) INCLUDE (TuNgay, DenNgay);
-- Mỗi nhân viên tối đa 1 giai đoạn công tác đang mở
IF INDEXPROPERTY(OBJECT_ID('dbo.LICHSU_CONGTAC'), 'UX_LSCT_DangMo', 'IndexID') IS NULL
    CREATE UNIQUE INDEX UX_LSCT_DangMo ON dbo.LICHSU_CONGTAC (MaNV) WHERE DenNgay IS NULL;

/* ---------- Vấn đề 4: job trừ chi tiêu quá 12 tháng theo kỳ ---------- */
IF INDEXPROPERTY(OBJECT_ID('dbo.CHITIEU_KY'), 'IX_CTK_Ky', 'IndexID') IS NULL
    CREATE INDEX IX_CTK_Ky ON dbo.CHITIEU_KY (Ky) INCLUDE (SoTien);
IF INDEXPROPERTY(OBJECT_ID('dbo.LOYALTY'), 'IX_LOY_MaHang', 'IndexID') IS NULL
    CREATE INDEX IX_LOY_MaHang ON dbo.LOYALTY (MaHang);

/* ---------- Tra cứu khác ---------- */
IF INDEXPROPERTY(OBJECT_ID('dbo.HOIVIEN'), 'IX_HV_HoTen', 'IndexID') IS NULL
    CREATE INDEX IX_HV_HoTen ON dbo.HOIVIEN (HoTen);
IF INDEXPROPERTY(OBJECT_ID('dbo.THANHTOAN'), 'IX_TT_MaHD', 'IndexID') IS NULL
    CREATE INDEX IX_TT_MaHD ON dbo.THANHTOAN (MaHD) INCLUDE (KetQua, SoTien);
IF INDEXPROPERTY(OBJECT_ID('dbo.NHATKY_TONKHO'), 'IX_NKTK_CN_SP_TG', 'IndexID') IS NULL
    CREATE INDEX IX_NKTK_CN_SP_TG ON dbo.NHATKY_TONKHO (MaCN, MaSP, ThoiDiem) INCLUDE (SLThayDoi, LoaiThayDoi);
IF INDEXPROPERTY(OBJECT_ID('dbo.HOANTIEN'), 'IX_HT_MaHD', 'IndexID') IS NULL
    CREATE INDEX IX_HT_MaHD ON dbo.HOANTIEN (MaHD);
GO

UPDATE STATISTICS dbo.CHECKIN;
UPDATE STATISTICS dbo.HOADON;
UPDATE STATISTICS dbo.LICHHEN_PT;
PRINT N'Đã tạo chỉ mục cho FitLifeHub.';
GO
