/*
    FitLife Hub - Giai doan 2
    File: 2_Create_Indexes.sql - tao 20 index de xuat (+5 index khoa ngoai tuy chon).
    CHI CHAY TREN FitLifeHub (ban toi uu). FitLifeHub_Original la baseline, KHONG tao index: file tu bo qua neu chay nham.
    Thu tu: 1_Check_And_Drop.sql (Phan 1: ket qua phai bang 0) -> 3_Benchmark.sql o FitLifeHub_Original (Phase 'Original')
            -> FILE NAY (o FitLifeHub) -> 3_Benchmark.sql o FitLifeHub (Phase 'Index') -> 4_Compare_And_Inventory.sql.
    PHAN I  : 12 index nhom 'Do truoc/sau' (co trong bang so sanh).
    PHAN II : 8 index ho tro / rang buoc (chi neu ly do thiet ke) + 5 index khoa ngoai tuy chon.
    Ten nhom (Nhom 1..7) trung voi cot 'Nhom' trong FitLifeHub_DanhSachIndex.xlsx.
    Truy van muon dung index filtered phai ghi lai dung dieu kien loc (xem 3_Benchmark.sql).
    Luu UTF-8 co BOM. Voi sqlcmd dung -I. Chua chay tren SQL Server.
*/
USE FitLifeHub;   -- chi tao index o ban toi uu, KHONG chay o FitLifeHub_Original
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON; -- bat buoc cho chi muc filtered
GO

IF DB_NAME() = N'FitLifeHub_Original'
BEGIN
    RAISERROR(N'DUNG: FitLifeHub_Original la CSDL goc (baseline), khong duoc tao index. Chuyen sang FitLifeHub roi chay lai.', 16, 1);
    SET NOEXEC ON;   -- bo qua toan bo file cho den SET NOEXEC OFF o cuoi
END
GO

/* ################ PHAN I: 12 INDEX DO TRUOC/SAU ################ */
/* ---- Nhom 1. Check-in ---- */

-- Mỗi gói chỉ có tối đa một lượt check-in đang mở (một phần RB8); tìm lượt đang mở để check-out; tác vụ đêm tự đóng
CREATE UNIQUE NONCLUSTERED INDEX UX_CHECKIN_MaDK_Mo
    ON dbo.CHECKIN (MaDK)
    INCLUDE (TGVao, MaTB)
    WHERE TGRa IS NULL
    ON [PRIMARY];   -- không dùng partition scheme: chỉ mục UNIQUE không chứa TGVao không thể aligned (xem 1_CreatePartition.sql)
GO

-- Danh sách và thống kê check-in theo thiết bị (chi nhánh) và khung giờ; tỷ lệ lấp đầy
CREATE NONCLUSTERED INDEX IX_CHECKIN_MaTB_TGVao
    ON dbo.CHECKIN (MaTB, TGVao)
    INCLUDE (TGRa, MaDK)
    ON [PRIMARY];   -- cố định ở [PRIMARY] để không bị kéo theo partition scheme nếu CHECKIN được partition
GO

-- Tra cứu lịch sử check-in của gói đăng ký; hội viên lâu chưa quay lại
CREATE NONCLUSTERED INDEX IX_CHECKIN_MaDK_TGVao
    ON dbo.CHECKIN (MaDK, TGVao)
    INCLUDE (TGRa, MaTB)
    ON [PRIMARY];   -- cố định ở [PRIMARY]: tránh dò qua mọi phân vùng khi tìm theo MaDK
GO

/* ---- Nhom 2. Gói đăng ký, hóa đơn, thanh toán ---- */

-- Khóa dự tuyển (MaHD, STT); JOIN với CT_HOADON; xác thực gói khi check-in; RB5
CREATE UNIQUE NONCLUSTERED INDEX UX_GOI_DANGKY_MaHD_STT
    ON dbo.GOI_DANGKY (MaHD, STT)
    INCLUDE (NgayBatDau, TrangThai);
GO

-- Lọc gói theo trạng thái và ngày bắt đầu; thống kê hội viên sắp hết hạn
CREATE NONCLUSTERED INDEX IX_GOI_DANGKY_TrangThai_NgayBatDau
    ON dbo.GOI_DANGKY (TrangThai, NgayBatDau)
    INCLUDE (MaHD, STT);
GO

-- Tra cứu hóa đơn của hội viên theo thời gian; đường đi từ hội viên đến gói đăng ký khi check-in
CREATE NONCLUSTERED INDEX IX_HOADON_MaHV_NgayLap
    ON dbo.HOADON (MaHV, NgayLap)
    INCLUDE (TongTien, GiamGia, TrangThai);
GO

-- Báo cáo doanh thu theo ngày, tháng, quý, năm; gói bán chạy theo kỳ (đi từ HOADON rồi seek CT_HOADON theo khóa chính)
CREATE NONCLUSTERED INDEX IX_HOADON_NgayLap
    ON dbo.HOADON (NgayLap)
    INCLUDE (MaNV, TrangThai, TongTien, GiamGia);
GO

/* ---- Nhom 3. Lịch PT ---- */

-- Chống Overbooking (RB12): không có hai lịch chưa hủy cùng HLV cùng giờ bắt đầu; lịch làm việc của HLV
CREATE UNIQUE NONCLUSTERED INDEX UX_LICHHEN_PT_MaNV_TGBatDau
    ON dbo.LICHHEN_PT (MaNV, TGBatDau)
    INCLUDE (TGKetThuc, TrangThai, MaDK, MaCN)
    WHERE TrangThai <> N'Đã hủy';
GO

-- Đếm số buổi PT đã giữ của gói (RB10); lịch hẹn của hội viên
CREATE NONCLUSTERED INDEX IX_LICHHEN_PT_MaDK_TGBatDau
    ON dbo.LICHHEN_PT (MaDK, TGBatDau)
    INCLUDE (TrangThai, TGHuy, DiemDanhGia);
GO

-- Tính hoa hồng theo tháng cho mọi HLV theo chi nhánh tại thời điểm tập; hiệu suất HLV
CREATE NONCLUSTERED INDEX IX_LICHHEN_PT_HoanThanh
    ON dbo.LICHHEN_PT (TGBatDau)
    INCLUDE (MaNV, MaCN, DiemDanhGia)
    WHERE TrangThai = N'Đã hoàn thành';
GO

/* ---- Nhom 5. Loyalty ---- */

-- Tác vụ đêm loại các kỳ chi tiêu đã ra khỏi cửa sổ 12 tháng
CREATE NONCLUSTERED INDEX IX_CHITIEU_KY_Ky
    ON dbo.CHITIEU_KY (Ky)
    INCLUDE (SoTien);
GO

/* ---- Nhom 6. Tồn kho và hoàn tiền ---- */

-- Tra cứu lịch sử biến động kho theo chi nhánh và sản phẩm; hỗ trợ khóa ngoại (MaCN, MaSP) → TONKHO
CREATE NONCLUSTERED INDEX IX_NHATKY_TONKHO_MaCN_MaSP_ThoiDiem
    ON dbo.NHATKY_TONKHO (MaCN, MaSP, ThoiDiem)
    INCLUDE (LoaiThayDoi, SLThayDoi, MaHD);
GO


/* ################ PHAN II: INDEX HO TRO / RANG BUOC ################ */
/* ---- Nhom 2. Gói đăng ký, hóa đơn, thanh toán ---- */

-- Xem lịch sử thanh toán của hóa đơn
CREATE NONCLUSTERED INDEX IX_THANHTOAN_MaHD_ThoiDiem
    ON dbo.THANHTOAN (MaHD, ThoiDiem)
    INCLUDE (SoTien, HinhThuc, KetQua);
GO

-- RB4: mỗi hóa đơn có tối đa một giao dịch thanh toán thành công
CREATE UNIQUE NONCLUSTERED INDEX UX_THANHTOAN_MaHD_ThanhCong
    ON dbo.THANHTOAN (MaHD)
    INCLUDE (SoTien)
    WHERE KetQua = N'Thành công';
GO

/* ---- Nhom 4. Nhân sự ---- */

-- RB18: mỗi nhân viên có tối đa một bản ghi công tác đang hiệu lực
CREATE UNIQUE NONCLUSTERED INDEX UX_LICHSU_CONGTAC_DangHieuLuc
    ON dbo.LICHSU_CONGTAC (MaNV)
    WHERE DenNgay IS NULL;
GO

-- Tra cứu nhân viên theo chi nhánh và thời gian công tác
CREATE NONCLUSTERED INDEX IX_LICHSU_CONGTAC_MaCN_TuNgay
    ON dbo.LICHSU_CONGTAC (MaCN, TuNgay)
    INCLUDE (DenNgay);
GO

/* ---- Nhom 6. Tồn kho và hoàn tiền ---- */

-- Tìm nhật ký kho của một hóa đơn khi hoàn tiền/hoàn trả hàng (RB15)
CREATE NONCLUSTERED INDEX IX_NHATKY_TONKHO_MaHD
    ON dbo.NHATKY_TONKHO (MaHD)
    WHERE MaHD IS NOT NULL;
GO

-- Tra cứu yêu cầu hoàn tiền theo trạng thái và thời gian (danh sách chờ duyệt)
CREATE NONCLUSTERED INDEX IX_HOANTIEN_TrangThaiDuyet_ThoiDiemYC
    ON dbo.HOANTIEN (TrangThaiDuyet, ThoiDiemYC)
    INCLUDE (MaHD, SoTienHoan);
GO

-- Kiểm tra RB14: tổng tiền hoàn của hóa đơn không vượt số đã thanh toán
CREATE NONCLUSTERED INDEX IX_HOANTIEN_MaHD
    ON dbo.HOANTIEN (MaHD)
    INCLUDE (TrangThaiDuyet, SoTienHoan);
GO

/* ---- Nhom 7. Hội viên (ràng buộc) ---- */

-- #20 Email duy nhất (RB1): ĐÃ được tạo trong AddConstraint.sql với tên UX_HOIVIEN_Email_NotNull nên KHÔNG tạo lại ở đây (tránh hai index trùng).
-- Số index tạo mới bởi file này: 19 (+5 tùy chọn).

/* ---- TUY CHON: chi muc khoa ngoai cho bang nho ---- */
CREATE NONCLUSTERED INDEX IX_THIETBI_MaCN       ON dbo.THIETBI (MaCN);
CREATE NONCLUSTERED INDEX IX_GOIDICHVU_MaDV     ON dbo.GOIDICHVU (MaDV);
CREATE NONCLUSTERED INDEX IX_CNDV_MaDV          ON dbo.CHINHANH_DICHVU (MaDV, MaCN);
CREATE NONCLUSTERED INDEX IX_DIEUCHINH_MaNV     ON dbo.DIEUCHINH_CHECKIN (MaNV);
CREATE NONCLUSTERED INDEX IX_LOYALTY_MaHang     ON dbo.LOYALTY (MaHang);
GO
SET NOEXEC OFF;
GO