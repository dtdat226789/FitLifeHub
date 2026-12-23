/* =====================================================================
   Kiểm tra dữ liệu mẫu có đúng ràng buộc nghiệp vụ không (chạy trên FitLifeHub hoặc FitLifeHub_Original).
   Mọi dòng "SoViPham" phải bằng 0. Dùng chụp minh chứng chất lượng dữ liệu cho báo cáo.
   @Today là NGÀY CHỐT của dữ liệu sinh (hóa đơn cuối cùng lập 31/12/2025), không phải ngày hiện tại:
   dữ liệu sinh không có lịch "Đã đặt" sau ngày chốt, và chi tiêu 12 tháng được tính đến ngày chốt (RB17).
   Sau khi chạy 04_du_lieu_demo.sql (dữ liệu lập hôm nay) các kiểm tra 3, 9, 10 vẫn đúng vì chỉ xét hội viên
   sinh tự động (mã chứa "-HV-") và mốc @Today cố định.
   ===================================================================== */
SET NOCOUNT ON;
DECLARE @Today DATE = '2025-12-31';
DECLARE @KyDau DATE = DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(@Today), MONTH(@Today), 1));   -- kỳ đầu của cửa sổ 12 tháng

SELECT KiemTra, SoViPham FROM (
SELECT 1 AS STT, N'HLV có 2 lịch (chưa hủy) giao nhau' AS KiemTra, COUNT(*) AS SoViPham
FROM dbo.LICHHEN_PT a JOIN dbo.LICHHEN_PT b ON b.MaNV = a.MaNV AND b.MaLH > a.MaLH
 AND a.TrangThai <> N'Đã hủy' AND b.TrangThai <> N'Đã hủy' AND a.TGBatDau < b.TGKetThuc AND b.TGBatDau < a.TGKetThuc
UNION ALL
SELECT 2, N'Lịch PT ở chi nhánh HLV không công tác vào ngày tập', COUNT(*)
FROM dbo.LICHHEN_PT lh
WHERE NOT EXISTS (SELECT 1 FROM dbo.LICHSU_CONGTAC l WHERE l.MaNV = lh.MaNV AND l.MaCN = lh.MaCN
                  AND l.TuNgay <= CAST(lh.TGBatDau AS DATE) AND (l.DenNgay IS NULL OR CAST(lh.TGBatDau AS DATE) < l.DenNgay))
UNION ALL
SELECT 3, N'Lịch "Đã đặt" nằm trong quá khứ', COUNT(*) FROM dbo.LICHHEN_PT WHERE TrangThai = N'Đã đặt' AND TGBatDau < @Today
UNION ALL
SELECT 4, N'Gói có số buổi đã dùng/đặt + còn lại khác SoBuoiPT (hủy muộn < 4 giờ vẫn tính là đã dùng, RB10)', COUNT(*)
FROM dbo.GOI_DANGKY g
CROSS APPLY (SELECT n = COUNT(*) FROM dbo.LICHHEN_PT lh WHERE lh.MaDK = g.MaDK
             AND (lh.TrangThai <> N'Đã hủy' OR lh.TGHuy > DATEADD(HOUR, -4, lh.TGBatDau))) x
WHERE g.SoBuoiPT > 0 AND x.n + g.SoBuoiConLai <> g.SoBuoiPT
UNION ALL
SELECT 5, N'Check-in ngoài thời hạn gói', COUNT(*)
FROM dbo.CHECKIN c JOIN dbo.GOI_DANGKY g ON g.MaDK = c.MaDK
JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
WHERE CAST(c.TGVao AS DATE) < g.NgayBatDau OR CAST(c.TGVao AS DATE) >= DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau)
UNION ALL
SELECT 6, N'Check-in ngoài giờ mở cửa', COUNT(*)
FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB JOIN dbo.CHINHANH cn ON cn.MaCN = tb.MaCN
WHERE CAST(c.TGVao AS TIME) < cn.GioMoCua OR CAST(c.TGVao AS TIME) >= cn.GioDongCua
   OR (c.TGRa IS NOT NULL AND (CAST(c.TGRa AS DATE) <> CAST(c.TGVao AS DATE) OR CAST(c.TGRa AS TIME) > cn.GioDongCua))
UNION ALL
SELECT 7, N'Check-in tại chi nhánh không có dịch vụ của gói', COUNT(*)
FROM dbo.CHECKIN c JOIN dbo.THIETBI tb ON tb.MaTB = c.MaTB JOIN dbo.GOI_DANGKY g ON g.MaDK = c.MaDK
JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
WHERE NOT EXISTS (SELECT 1 FROM dbo.CHINHANH_DICHVU cd WHERE cd.MaCN = tb.MaCN AND cd.MaDV = gd.MaDV)
UNION ALL
SELECT 8, N'Nhân viên có giai đoạn công tác chồng lấn', COUNT(*)
FROM dbo.LICHSU_CONGTAC a JOIN dbo.LICHSU_CONGTAC b ON b.MaNV = a.MaNV AND b.TuNgay > a.TuNgay
WHERE b.TuNgay < ISNULL(a.DenNgay, '99991231')
UNION ALL
SELECT 9, N'CHITIEU_KY khác (hóa đơn đã thanh toán - hoàn tiền đã duyệt) theo tháng, 12 tháng gần nhất (hội viên mẫu)', COUNT(*)
FROM (SELECT hd.MaHV, Ky = DATEFROMPARTS(YEAR(hd.NgayLap), MONTH(hd.NgayLap), 1),
             S = SUM(hd.TongTien - ISNULL(hf.SoTienHoan, 0))
      FROM dbo.HOADON hd
      OUTER APPLY (SELECT SoTienHoan = SUM(h.SoTienHoan) FROM dbo.HOANTIEN h
                   WHERE h.MaHD = hd.MaHD AND h.TrangThaiDuyet = N'Đã duyệt') hf
      WHERE hd.MaHV LIKE '%-HV-%' AND hd.NgayLap >= @KyDau
        AND hd.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')
      GROUP BY hd.MaHV, DATEFROMPARTS(YEAR(hd.NgayLap), MONTH(hd.NgayLap), 1)
      HAVING SUM(hd.TongTien - ISNULL(hf.SoTienHoan, 0)) > 0) e
FULL JOIN (SELECT MaHV, Ky, SoTien FROM dbo.CHITIEU_KY WHERE MaHV LIKE '%-HV-%' AND Ky >= @KyDau) k
       ON k.MaHV = e.MaHV AND k.Ky = e.Ky
WHERE ISNULL(e.S, 0) <> ISNULL(k.SoTien, 0)
UNION ALL
SELECT 10, N'LOYALTY.TongChiTieu12T khác tổng CHITIEU_KY 12 tháng (hội viên mẫu)', COUNT(*)
FROM dbo.LOYALTY l
CROSS APPLY (SELECT s = SUM(k.SoTien) FROM dbo.CHITIEU_KY k WHERE k.MaHV = l.MaHV
             AND k.Ky >= @KyDau) x
WHERE l.MaHV LIKE '%-HV-%' AND ISNULL(x.s, 0) <> l.TongChiTieu12T
UNION ALL
SELECT 11, N'Hạng không khớp tổng chi tiêu 12 tháng', COUNT(*)
FROM dbo.LOYALTY l
OUTER APPLY (SELECT TOP (1) h.MaHang FROM dbo.HANG h WHERE h.NguongDuoi <= l.TongChiTieu12T ORDER BY h.NguongDuoi DESC) h
WHERE l.MaHV LIKE '%-HV-%' AND ISNULL(l.MaHang, '') <> ISNULL(h.MaHang, '')   -- dưới ngưỡng Silver: chưa có hạng
UNION ALL
SELECT 12, N'Tồn kho khác tổng nhật ký nhập/xuất', COUNT(*)
FROM dbo.TONKHO t
CROSS APPLY (SELECT s = SUM(n.SLThayDoi) FROM dbo.NHATKY_TONKHO n WHERE n.MaCN = t.MaCN AND n.MaSP = t.MaSP) x
WHERE ISNULL(x.s, 0) <> t.SoLuongTon
UNION ALL
SELECT 13, N'Hóa đơn có TongTien khác tổng chi tiết - giảm giá', COUNT(*)
FROM dbo.HOADON hd CROSS APPLY (SELECT s = SUM(SoLuong * DonGia) FROM dbo.CT_HOADON ct WHERE ct.MaHD = hd.MaHD) x
WHERE x.s - hd.GiamGia <> hd.TongTien
UNION ALL
SELECT 14, N'LOYALTY.DiemThuong khác điểm tính từ hóa đơn (1 điểm/100.000 đ mỗi hóa đơn, trừ hoàn tiền; hội viên mẫu)', COUNT(*)
FROM dbo.LOYALTY l
CROSS APPLY (SELECT P = SUM(FLOOR(hd.TongTien / 100000) - FLOOR(ISNULL(hf.SoTienHoan, 0) / 100000))
             FROM dbo.HOADON hd
             OUTER APPLY (SELECT SoTienHoan = SUM(h.SoTienHoan) FROM dbo.HOANTIEN h
                          WHERE h.MaHD = hd.MaHD AND h.TrangThaiDuyet = N'Đã duyệt') hf
             WHERE hd.MaHV = l.MaHV AND hd.TrangThai IN (N'Đã thanh toán', N'Hoàn một phần', N'Hoàn toàn bộ')) x
WHERE l.MaHV LIKE '%-HV-%' AND l.DiemThuong <> CASE WHEN ISNULL(x.P, 0) < 0 THEN 0 ELSE ISNULL(x.P, 0) END
) t ORDER BY STT;

-- Thông tin thêm (không phải vi phạm)
SELECT N'Số chi nhánh' AS ChiSo, COUNT(*) AS GiaTri FROM dbo.CHINHANH
UNION ALL SELECT N'Gói đang hoạt động còn hạn tại ngày chốt (@Today)', COUNT(*) FROM dbo.GOI_DANGKY g
  JOIN dbo.CT_HOADON ct ON ct.MaHD = g.MaHD AND ct.STT = g.STT JOIN dbo.GOIDICHVU gd ON gd.MaGoi = ct.MaGoi
  WHERE g.TrangThai = N'Đang hoạt động' AND g.NgayBatDau <= @Today AND DATEADD(MONTH, gd.ThoiHan, g.NgayBatDau) > @Today
UNION ALL SELECT N'HLV từng điều chuyển', COUNT(DISTINCT MaNV) FROM dbo.LICHSU_CONGTAC WHERE DenNgay IS NOT NULL
UNION ALL SELECT N'Lượt check-in', COUNT(*) FROM dbo.CHECKIN
UNION ALL SELECT N'Lịch PT', COUNT(*) FROM dbo.LICHHEN_PT
UNION ALL SELECT N'Hóa đơn', COUNT(*) FROM dbo.HOADON;