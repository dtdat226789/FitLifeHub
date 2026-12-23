/*
    FitLife Hub - Giai doan 2
    File: 1_CheckAndDrop.sql
    Chay SAU CreateTables + AddConstraint + sinh du lieu, TRUOC 2_Create_Indexes.sql.
    CSDL: PHAN 1 (chi doc) chay duoc o FitLifeHub_Original hoac FitLifeHub (du lieu giong nhau).
          PHAN 2 (DROP INDEX) chi danh cho FitLifeHub; o FitLifeHub_Original file tu bo qua PHAN 2 (SET NOEXEC) de khong xoa nham.
    PHAN 1 (A,B,C): chi DOC - kiem tra du lieu co vi pham tinh UNIQUE cua index #1,#4,#9,#10,#13,#20 hay khong.
                    Cot SoNhomVaoPham > 0 thi CREATE UNIQUE INDEX se loi (1505/2601): xu ly truoc khi tao.
    PHAN 2 (D)    : XOA cac index de xuat (24; KHONG xoa UX_HOIVIEN_Email_NotNull cua AddConstraint) (de do 'Truoc' hoac chay lai). Khong dung vao PK/FK.
                    Luu y: neu AddConstraint.sql da tao UNIQUE bang ten UX_* thi lenh DROP cung xoa chung.
    Gia tri chuoi trang thai (N'Thành công', N'Đã hủy', ...) lay theo thiet ke Giai doan 1: doi chieu voi CSDL that.
    Luu UTF-8 co BOM. Voi sqlcmd dung -I. Chua chay tren SQL Server; da kiem logic tren SQLite va cu phap bang sqlglot.
*/
USE [FitLifeHub];   -- PHAN 1 (chi doc) co the doi thanh FitLifeHub_Original; PHAN 2 (DROP INDEX) chi dung cho FitLifeHub
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON; -- bat buoc cho chi muc filtered
GO

/* ============ PHAN 1: KIEM TRA VI PHAM UNIQUE ============ */
-- ===== PHAN A: BANG TOM TAT (mot dong moi chi muc) =====
SELECT 1 AS SoIndex, N'UX_CHECKIN_MaDK_Mo' AS TenIndex, (SELECT COUNT(*) FROM (SELECT MaDK FROM dbo.CHECKIN WHERE TGRa IS NULL GROUP BY MaDK HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
UNION ALL
SELECT 4 AS SoIndex, N'UX_GOI_DANGKY_MaHD_STT' AS TenIndex, (SELECT COUNT(*) FROM (SELECT MaHD, STT FROM dbo.GOI_DANGKY GROUP BY MaHD, STT HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
UNION ALL
SELECT 9 AS SoIndex, N'UX_THANHTOAN_MaHD_ThanhCong' AS TenIndex, (SELECT COUNT(*) FROM (SELECT MaHD FROM dbo.THANHTOAN WHERE KetQua = N'Thành công' GROUP BY MaHD HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
UNION ALL
SELECT 10 AS SoIndex, N'UX_LICHHEN_PT_MaNV_TGBatDau' AS TenIndex, (SELECT COUNT(*) FROM (SELECT MaNV, TGBatDau FROM dbo.LICHHEN_PT WHERE TrangThai <> N'Đã hủy' GROUP BY MaNV, TGBatDau HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
UNION ALL
SELECT 13 AS SoIndex, N'UX_LICHSU_CONGTAC_DangHieuLuc' AS TenIndex, (SELECT COUNT(*) FROM (SELECT MaNV FROM dbo.LICHSU_CONGTAC WHERE DenNgay IS NULL GROUP BY MaNV HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
UNION ALL
SELECT 20 AS SoIndex, N'UX_HOIVIEN_Email' AS TenIndex, (SELECT COUNT(*) FROM (SELECT Email FROM dbo.HOIVIEN WHERE Email IS NOT NULL GROUP BY Email HAVING COUNT(*) > 1) x) AS SoNhomVaoPham
ORDER BY SoIndex;
GO

-- ===== PHAN B: CHI TIET TUNG CHI MUC =====

-- ---- Index #1: UX_CHECKIN_MaDK_Mo ----
-- Mỗi gói (MaDK) có nhiều hơn một lượt check-in đang mở (TGRa IS NULL)
-- Nguyen nhan thuong gap: Bộ sinh dữ liệu để TGRa NULL ngẫu nhiên cho nhiều lượt cũ của cùng một gói.
SELECT MaDK, COUNT(*) AS SoLuotMo, MIN(TGVao) AS TGVaoSomNhat, MAX(TGVao) AS TGVaoMuonNhat
FROM dbo.CHECKIN
WHERE TGRa IS NULL
GROUP BY MaDK
HAVING COUNT(*) > 1
ORDER BY SoLuotMo DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Giu luot mo moi nhat cua MOI HOI VIEN (xu ly dong thoi #1 va RB8), dong cac luot mo cu hon (tu dong dong).
-- Hoi vien khach (HOADON.MaHV IS NULL) duoc tach rieng theo tung luot. Gio dong chi mang tinh minh hoa (TGVao + 2 gio):
-- thay bang gio dong cua chi nhanh neu muon dung RB8. Chay trong BEGIN TRAN va kiem tra lai bang Phan A truoc khi COMMIT.
-- ;WITH x AS (
--     SELECT c.MaCheckIn,
--            ROW_NUMBER() OVER (PARTITION BY ISNULL(h.MaHV, c.MaCheckIn) ORDER BY c.TGVao DESC) AS rn
--     FROM dbo.CHECKIN c
--     JOIN dbo.GOI_DANGKY g ON g.MaDK = c.MaDK
--     JOIN dbo.HOADON h ON h.MaHD = g.MaHD
--     WHERE c.TGRa IS NULL)
-- UPDATE c SET TGRa = DATEADD(HOUR, 2, c.TGVao), TuDongDong = 1
-- FROM dbo.CHECKIN c JOIN x ON x.MaCheckIn = c.MaCheckIn
-- WHERE x.rn > 1;
GO

-- ---- Index #4: UX_GOI_DANGKY_MaHD_STT ----
-- Cặp (MaHD, STT) xuất hiện nhiều hơn một lần trong GOI_DANGKY
-- Nguyen nhan thuong gap: Sinh nhiều gói đăng ký cho cùng một dòng hóa đơn (mỗi dòng bán gói có SoLuong = 1 nên chỉ ứng với một gói).
SELECT MaHD, STT, COUNT(*) AS SoGoi, MIN(MaDK) AS MaDK_Dau, MAX(MaDK) AS MaDK_Cuoi
FROM dbo.GOI_DANGKY
GROUP BY MaHD, STT
HAVING COUNT(*) > 1
ORDER BY SoGoi DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Sinh lai du lieu: moi dong CT_HOADON ban goi chi sinh dung mot ban ghi GOI_DANGKY.
-- Neu muon xoa du, giu MaDK nho nhat moi cap (MaHD, STT) va kiem tra khong co CHECKIN/LICHHEN_PT tham chieu MaDK bi xoa.
GO

-- ---- Index #9: UX_THANHTOAN_MaHD_ThanhCong ----
-- Hóa đơn có nhiều hơn một giao dịch thanh toán thành công
-- Nguyen nhan thuong gap: Sinh ngẫu nhiên nhiều giao dịch cho một hóa đơn, mỗi giao dịch đều ngẫu nhiên là thành công.
SELECT MaHD, COUNT(*) AS SoGiaoDichThanhCong, SUM(SoTien) AS TongSoTien
FROM dbo.THANHTOAN
WHERE KetQua = N'Thành công'
GROUP BY MaHD
HAVING COUNT(*) > 1
ORDER BY SoGiaoDichThanhCong DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Sinh lai du lieu (khong sua KetQua de che loi, vi lam sai so tien thu).
-- Neu bat buoc: giu giao dich thanh cong som nhat, doi cac giao dich con lai thanh N'Thất bại'.
-- ;WITH x AS (
--     SELECT MaTT, ROW_NUMBER() OVER (PARTITION BY MaHD ORDER BY ThoiDiem, MaTT) AS rn
--     FROM dbo.THANHTOAN WHERE KetQua = N'Thành công')
-- UPDATE t SET KetQua = N'Thất bại'
-- FROM dbo.THANHTOAN t JOIN x ON x.MaTT = t.MaTT
-- WHERE x.rn > 1;
GO

-- ---- Index #10: UX_LICHHEN_PT_MaNV_TGBatDau ----
-- HLV có nhiều hơn một lịch chưa hủy với cùng giờ bắt đầu
-- Nguyen nhan thuong gap: Chọn HLV và giờ bắt đầu ngẫu nhiên: với khoảng 70.000 lịch trên ít HLV, trùng cặp (HLV, giờ) rất dễ xảy ra.
SELECT MaNV, TGBatDau, COUNT(*) AS SoLich, MIN(MaLH) AS MaLH_Dau, MAX(MaLH) AS MaLH_Cuoi
FROM dbo.LICHHEN_PT
WHERE TrangThai <> N'Đã hủy'
GROUP BY MaNV, TGBatDau
HAVING COUNT(*) > 1
ORDER BY SoLich DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Cach 1 (khuyen dung): sinh lai du lieu bang GenerateSampleData_fixed.py (moi lich chua huy chi chon khung gio HLV chua bi chiem).
-- Cach 2 (sua nhanh tren du lieu da nap): danh dau cac lich trung cu hon la 'Da huy' (giu lich co MaLH nho nhat). Khong xoa vi
-- LICHHEN_PT co the duoc tham chieu (RB10). CK_LICHHEN_PT_ThongTinHuy bat buoc co LyDoHuy va TGHuy khi 'Da huy'.
-- Luu y: cach 2 chi xu ly trung gio bat dau, KHONG xu ly lich giao nhau (RB12, xem Phan C); khong thay the viec sinh lai du lieu.
-- ;WITH x AS (
--     SELECT MaLH, ROW_NUMBER() OVER (PARTITION BY MaNV, TGBatDau ORDER BY MaLH) AS rn
--     FROM dbo.LICHHEN_PT WHERE TrangThai <> N'Đã hủy')
-- UPDATE l SET TrangThai = N'Đã hủy', LyDoHuy = N'Trùng lịch HLV (xử lý dữ liệu kiểm thử)', TGHuy = DATEADD(DAY, -1, l.TGBatDau), DiemDanhGia = NULL
-- FROM dbo.LICHHEN_PT l JOIN x ON x.MaLH = l.MaLH
-- WHERE x.rn > 1;
GO

-- ---- Index #13: UX_LICHSU_CONGTAC_DangHieuLuc ----
-- Nhân viên có nhiều hơn một bản ghi công tác đang hiệu lực (DenNgay IS NULL)
-- Nguyen nhan thuong gap: Sinh lịch sử điều chuyển mà quên đóng DenNgay của bản ghi cũ khi tạo bản ghi mới.
SELECT MaNV, COUNT(*) AS SoBanGhiMo, MIN(TuNgay) AS TuNgaySom, MAX(TuNgay) AS TuNgayMuon
FROM dbo.LICHSU_CONGTAC
WHERE DenNgay IS NULL
GROUP BY MaNV
HAVING COUNT(*) > 1
ORDER BY SoBanGhiMo DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Dong ban ghi cu bang TuNgay cua ban ghi ke tiep (dung RB18).
-- UPDATE l SET DenNgay = k.TuNgayKe
-- FROM dbo.LICHSU_CONGTAC l
-- JOIN (SELECT MaNV, TuNgay, LEAD(TuNgay) OVER (PARTITION BY MaNV ORDER BY TuNgay) AS TuNgayKe
--       FROM dbo.LICHSU_CONGTAC) k ON k.MaNV = l.MaNV AND k.TuNgay = l.TuNgay
-- WHERE l.DenNgay IS NULL AND k.TuNgayKe IS NOT NULL;
GO

-- ---- Index #20: UX_HOIVIEN_Email ----
-- Email (khác NULL) xuất hiện nhiều hơn một lần trong HOIVIEN (chỉ mục #20, kiểm tra thêm)
-- Nguyen nhan thuong gap: Bộ sinh dữ liệu lấy email từ danh sách nhỏ nên lặp lại. Lưu ý collation không phân biệt hoa thường: A@x.com và a@x.com bị coi là trùng.
SELECT Email, COUNT(*) AS SoHoiVien, MIN(MaHV) AS MaHV_Dau, MAX(MaHV) AS MaHV_Cuoi
FROM dbo.HOIVIEN
WHERE Email IS NOT NULL
GROUP BY Email
HAVING COUNT(*) > 1
ORDER BY SoHoiVien DESC;
GO
-- Cach xu ly (bo chu thich de chay):
-- Sinh lai Email duy nhat (vd ghep MaHV vao ten email) hoac dat NULL cho cac ban sao.
GO

-- ===== PHAN C: KIEM TRA LIEN QUAN (KHONG CHAN VIEC TAO INDEX) =====

-- RB8: Hội viên có nhiều hơn một lượt check-in đang mở qua các gói khác nhau (index #1 chỉ chặn theo từng gói)
SELECT h.MaHV, COUNT(*) AS SoLuotMo
FROM dbo.CHECKIN c
JOIN dbo.GOI_DANGKY g ON g.MaDK = c.MaDK
JOIN dbo.HOADON h ON h.MaHD = g.MaHD
WHERE c.TGRa IS NULL AND h.MaHV IS NOT NULL
GROUP BY h.MaHV
HAVING COUNT(*) > 1;
GO

-- RB5: Dòng hóa đơn của GOI_DANGKY không phải dòng bán gói hoặc có SoLuong khác 1 (liên quan index #4)
SELECT g.MaDK, g.MaHD, g.STT, ct.MaGoi, ct.SoLuong
FROM dbo.GOI_DANGKY g
LEFT JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT
WHERE ct.MaHD IS NULL OR ct.MaGoi IS NULL OR ct.SoLuong <> 1;
GO

-- RB12: Hai lịch chưa hủy của cùng một HLV giao nhau về thời gian (index #10 chỉ chặn trùng giờ bắt đầu)
SELECT a.MaNV, a.MaLH AS MaLH_A, b.MaLH AS MaLH_B, a.TGBatDau AS BatDau_A, a.TGKetThuc AS KetThuc_A, b.TGBatDau AS BatDau_B
FROM dbo.LICHHEN_PT a
JOIN dbo.LICHHEN_PT b
  ON b.MaNV = a.MaNV AND b.MaLH > a.MaLH
 AND b.TGBatDau < a.TGKetThuc AND a.TGBatDau < b.TGKetThuc
WHERE a.TrangThai <> N'Đã hủy' AND b.TrangThai <> N'Đã hủy';
GO

-- RB18: Khoảng công tác của cùng một nhân viên chồng lấn nhau (index #13 chỉ chặn nhiều bản ghi mở)
SELECT a.MaNV, a.TuNgay AS TuNgay_A, a.DenNgay AS DenNgay_A, b.TuNgay AS TuNgay_B, b.DenNgay AS DenNgay_B
FROM dbo.LICHSU_CONGTAC a
JOIN dbo.LICHSU_CONGTAC b
  ON b.MaNV = a.MaNV AND b.TuNgay > a.TuNgay
 AND (a.DenNgay IS NULL OR a.DenNgay > b.TuNgay);
GO


/* ============ PHAN 2 (D): XOA TOAN BO INDEX DE XUAT ============ */
IF DB_NAME() = N'FitLifeHub_Original'
BEGIN
    RAISERROR(N'Bo qua PHAN 2: FitLifeHub_Original la CSDL goc (baseline), khong co index de xoa. Chuyen sang FitLifeHub neu can.', 10, 1) WITH NOWAIT;
    SET NOEXEC ON;   -- bo qua cac lenh con lai cho den SET NOEXEC OFF o cuoi file
END
GO
-- Chi chay khi can ve trang thai 'Truoc' hoac tao lai. Can SQL Server 2016+.
DROP INDEX IF EXISTS UX_CHECKIN_MaDK_Mo ON dbo.CHECKIN;
DROP INDEX IF EXISTS IX_CHECKIN_MaTB_TGVao ON dbo.CHECKIN;
DROP INDEX IF EXISTS IX_CHECKIN_MaDK_TGVao ON dbo.CHECKIN;
DROP INDEX IF EXISTS UX_GOI_DANGKY_MaHD_STT ON dbo.GOI_DANGKY;
DROP INDEX IF EXISTS IX_GOI_DANGKY_TrangThai_NgayBatDau ON dbo.GOI_DANGKY;
DROP INDEX IF EXISTS IX_HOADON_MaHV_NgayLap ON dbo.HOADON;
DROP INDEX IF EXISTS IX_HOADON_NgayLap ON dbo.HOADON;
DROP INDEX IF EXISTS IX_THANHTOAN_MaHD_ThoiDiem ON dbo.THANHTOAN;
DROP INDEX IF EXISTS UX_THANHTOAN_MaHD_ThanhCong ON dbo.THANHTOAN;
DROP INDEX IF EXISTS UX_LICHHEN_PT_MaNV_TGBatDau ON dbo.LICHHEN_PT;
DROP INDEX IF EXISTS IX_LICHHEN_PT_MaDK_TGBatDau ON dbo.LICHHEN_PT;
DROP INDEX IF EXISTS IX_LICHHEN_PT_HoanThanh ON dbo.LICHHEN_PT;
DROP INDEX IF EXISTS UX_LICHSU_CONGTAC_DangHieuLuc ON dbo.LICHSU_CONGTAC;
DROP INDEX IF EXISTS IX_LICHSU_CONGTAC_MaCN_TuNgay ON dbo.LICHSU_CONGTAC;
DROP INDEX IF EXISTS IX_CHITIEU_KY_Ky ON dbo.CHITIEU_KY;
DROP INDEX IF EXISTS IX_NHATKY_TONKHO_MaCN_MaSP_ThoiDiem ON dbo.NHATKY_TONKHO;
DROP INDEX IF EXISTS IX_NHATKY_TONKHO_MaHD ON dbo.NHATKY_TONKHO;
DROP INDEX IF EXISTS IX_HOANTIEN_TrangThaiDuyet_ThoiDiemYC ON dbo.HOANTIEN;
DROP INDEX IF EXISTS IX_HOANTIEN_MaHD ON dbo.HOANTIEN;
DROP INDEX IF EXISTS IX_THIETBI_MaCN ON dbo.THIETBI;
DROP INDEX IF EXISTS IX_GOIDICHVU_MaDV ON dbo.GOIDICHVU;
DROP INDEX IF EXISTS IX_CNDV_MaDV ON dbo.CHINHANH_DICHVU;
DROP INDEX IF EXISTS IX_DIEUCHINH_MaNV ON dbo.DIEUCHINH_CHECKIN;
DROP INDEX IF EXISTS IX_LOYALTY_MaHang ON dbo.LOYALTY;
GO
SET NOEXEC OFF;
GO