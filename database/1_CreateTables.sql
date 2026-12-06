/*
    FitLife Hub - Giai doan 2
    File: CreateTable.sql
    Muc dich: Tao 25 bang va khoa chinh (PK).
    Chay file nay truoc AddConstraint.sql.

    Luu y:
    - Chay trong database FitLifeHub (hoac database do nhom da tao).
    - Cac FK, UNIQUE, CHECK duoc khai bao trong AddConstraint.sql.
*/

-- Neu chua co database, bo comment 2 dong duoi va chay rieng:
-- CREATE DATABASE FitLifeHub;
-- GO
-- USE FitLifeHub;
-- GO

/* =========================================================
   NHOM 1 - CHI NHANH, DICH VU, SAN PHAM VA THIET BI
   ========================================================= */

CREATE TABLE dbo.CHINHANH (
    MaCN            VARCHAR(20)    NOT NULL,
    TenCN           NVARCHAR(100)  NOT NULL,
    DiaChi          NVARCHAR(255)  NOT NULL,
    SDT             VARCHAR(15)    NOT NULL,
    GioMoCua        TIME(0)        NOT NULL,
    GioDongCua      TIME(0)        NOT NULL,
    SucChua         INT            NOT NULL,
    CONSTRAINT PK_CHINHANH PRIMARY KEY (MaCN)
);
GO

CREATE TABLE dbo.DICHVU (
    MaDV            VARCHAR(20)    NOT NULL,
    TenDV           NVARCHAR(100)  NOT NULL,
    NhomDV          NVARCHAR(50)   NOT NULL,
    CONSTRAINT PK_DICHVU PRIMARY KEY (MaDV)
);
GO

CREATE TABLE dbo.CHINHANH_DICHVU (
    MaCN            VARCHAR(20)    NOT NULL,
    MaDV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_CHINHANH_DICHVU PRIMARY KEY (MaCN, MaDV)
);
GO

CREATE TABLE dbo.GOIDICHVU (
    MaGoi           VARCHAR(20)    NOT NULL,
    TenGoi          NVARCHAR(100)  NOT NULL,
    ThoiHan         INT            NOT NULL,
    SoBuoiPT        INT            NOT NULL,
    GiaTien         DECIMAL(18,2)  NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    MaDV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_GOIDICHVU PRIMARY KEY (MaGoi)
);
GO

CREATE TABLE dbo.SANPHAM (
    MaSP            VARCHAR(20)    NOT NULL,
    TenSP           NVARCHAR(100)  NOT NULL,
    LoaiSP          NVARCHAR(50)   NOT NULL,
    GiaBan          DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_SANPHAM PRIMARY KEY (MaSP)
);
GO

CREATE TABLE dbo.THIETBI (
    MaTB            VARCHAR(20)    NOT NULL,
    LoaiTB          NVARCHAR(100)  NOT NULL,
    ViTri           NVARCHAR(150)  NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    MaCN            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_THIETBI PRIMARY KEY (MaTB)
);
GO

/* =========================================================
   NHOM 2 - NHAN VIEN VA LICH SU CONG TAC
   ========================================================= */

CREATE TABLE dbo.NHANVIEN (
    MaNV            VARCHAR(20)    NOT NULL,
    HoTen           NVARCHAR(100)  NOT NULL,
    SDT             VARCHAR(15)    NOT NULL,
    ChucVu          NVARCHAR(50)   NOT NULL,
    CONSTRAINT PK_NHANVIEN PRIMARY KEY (MaNV)
);
GO

CREATE TABLE dbo.LICHSU_CONGTAC (
    MaNV            VARCHAR(20)    NOT NULL,
    TuNgay          DATE           NOT NULL,
    DenNgay         DATE           NULL,
    MaCN            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_LICHSU_CONGTAC PRIMARY KEY (MaNV, TuNgay)
);
GO

CREATE TABLE dbo.LICHSU_LUONG (
    MaNV            VARCHAR(20)    NOT NULL,
    NgayHieuLuc     DATE           NOT NULL,
    LuongCoBan      DECIMAL(18,2)  NOT NULL,
    MucHoaHongBuoi  DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_LICHSU_LUONG PRIMARY KEY (MaNV, NgayHieuLuc)
);
GO

/* =========================================================
   NHOM 3 - HOI VIEN VA KHACH HANG THAN THIET
   ========================================================= */

CREATE TABLE dbo.HOIVIEN (
    MaHV            VARCHAR(15)    NOT NULL,
    HoTen           NVARCHAR(100)  NOT NULL,
    CCCD            CHAR(12)       NOT NULL,
    SDT             VARCHAR(15)    NOT NULL,
    Email           VARCHAR(100)   NULL,
    GioiTinh        NVARCHAR(10)   NOT NULL,
    NgaySinh        DATE           NOT NULL,
    NgayDangKy      DATE           NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    CONSTRAINT PK_HOIVIEN PRIMARY KEY (MaHV)
);
GO

CREATE TABLE dbo.HANG (
    MaHang          VARCHAR(20)    NOT NULL,
    TenHang         NVARCHAR(50)   NOT NULL,
    NguongDuoi      DECIMAL(18,2)  NOT NULL,
    NguongTren      DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_HANG PRIMARY KEY (MaHang)
);
GO

CREATE TABLE dbo.LOYALTY (
    MaHV            VARCHAR(15)    NOT NULL,
    DiemThuong      INT            NOT NULL,
    TongChiTieu12T  DECIMAL(18,2)  NOT NULL,
    NgayCapNhat     DATETIME2(0)   NOT NULL,
    MaHang          VARCHAR(20)    NULL,
    CONSTRAINT PK_LOYALTY PRIMARY KEY (MaHV)
);
GO

CREATE TABLE dbo.CHITIEU_KY (
    MaHV            VARCHAR(15)    NOT NULL,
    Ky              DATE           NOT NULL,
    SoTien          DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_CHITIEU_KY PRIMARY KEY (MaHV, Ky)
);
GO

CREATE TABLE dbo.LICHSU_HANG (
    MaHV            VARCHAR(15)    NOT NULL,
    ThoiDiem        DATETIME2(0)   NOT NULL,
    HangCu          VARCHAR(20)    NULL,
    HangMoi         VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_LICHSU_HANG PRIMARY KEY (MaHV, ThoiDiem)
);
GO

/* =========================================================
   NHOM 4 - HOA DON, THANH TOAN VA HOAN TIEN
   ========================================================= */

CREATE TABLE dbo.HOADON (
    MaHD            VARCHAR(20)    NOT NULL,
    NgayLap         DATE           NOT NULL,
    GiamGia         DECIMAL(18,2)  NOT NULL,
    TongTien        DECIMAL(18,2)  NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    MaHV            VARCHAR(15)    NULL,
    MaNV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_HOADON PRIMARY KEY (MaHD)
);
GO

CREATE TABLE dbo.THANHTOAN (
    MaTT            VARCHAR(20)    NOT NULL,
    HinhThuc        NVARCHAR(30)   NOT NULL,
    MaGiaoDich      VARCHAR(100)   NULL,
    SoTien          DECIMAL(18,2)  NOT NULL,
    ThoiDiem        DATETIME2(0)   NOT NULL,
    KetQua          NVARCHAR(30)   NOT NULL,
    MaHD            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_THANHTOAN PRIMARY KEY (MaTT)
);
GO

CREATE TABLE dbo.CT_HOADON (
    MaHD            VARCHAR(20)    NOT NULL,
    STT             INT            NOT NULL,
    SoLuong         INT            NOT NULL,
    DonGia          DECIMAL(18,2)  NOT NULL,
    MaGoi           VARCHAR(20)    NULL,
    MaSP            VARCHAR(20)    NULL,
    CONSTRAINT PK_CT_HOADON PRIMARY KEY (MaHD, STT)
);
GO

CREATE TABLE dbo.HOANTIEN (
    MaPhieuHoan     VARCHAR(20)    NOT NULL,
    ThoiDiemYC      DATETIME2(0)   NOT NULL,
    LyDo            NVARCHAR(500)  NOT NULL,
    SoTienHoan      DECIMAL(18,2)  NOT NULL,
    TrangThaiDuyet  NVARCHAR(30)   NOT NULL,
    ThoiDiemDuyet   DATETIME2(0)   NULL,
    MaHD            VARCHAR(20)    NOT NULL,
    MaNVThucHien    VARCHAR(20)    NOT NULL,
    MaNVPheDuyet    VARCHAR(20)    NULL,
    CONSTRAINT PK_HOANTIEN PRIMARY KEY (MaPhieuHoan)
);
GO

CREATE TABLE dbo.CT_HOANTIEN (
    MaPhieuHoan     VARCHAR(20)    NOT NULL,
    STT             INT            NOT NULL,
    SoLuongHoan     INT            NOT NULL,
    SoTienHoan      DECIMAL(18,2)  NOT NULL,
    CONSTRAINT PK_CT_HOANTIEN PRIMARY KEY (MaPhieuHoan, STT)
);
GO

/* =========================================================
   NHOM 5 - DANG KY GOI, CHECK-IN, LICH PT VA TON KHO
   ========================================================= */

CREATE TABLE dbo.GOI_DANGKY (
    MaDK            VARCHAR(20)    NOT NULL,
    NgayBatDau      DATE           NOT NULL,
    SoBuoiPT        INT            NOT NULL,
    SoBuoiConLai    INT            NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    MaHD            VARCHAR(20)    NOT NULL,
    STT             INT            NOT NULL,
    CONSTRAINT PK_GOI_DANGKY PRIMARY KEY (MaDK)
);
GO

CREATE TABLE dbo.CHECKIN (
    MaCheckIn       VARCHAR(20)    NOT NULL,
    TGVao           DATETIME2(0)   NOT NULL,
    TGRa            DATETIME2(0)   NULL,
    TuDongDong      BIT            NOT NULL,
    MaDK            VARCHAR(20)    NOT NULL,
    MaTB            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_CHECKIN PRIMARY KEY (MaCheckIn)
);
GO

CREATE TABLE dbo.DIEUCHINH_CHECKIN (
    MaCheckIn       VARCHAR(20)    NOT NULL,
    ThoiDiemDC      DATETIME2(0)   NOT NULL,
    LyDoDC          NVARCHAR(500)  NOT NULL,
    MaNV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_DIEUCHINH_CHECKIN PRIMARY KEY (MaCheckIn, ThoiDiemDC)
);
GO

CREATE TABLE dbo.LICHHEN_PT (
    MaLH            VARCHAR(20)    NOT NULL,
    TGBatDau        DATETIME2(0)   NOT NULL,
    TGKetThuc       DATETIME2(0)   NOT NULL,
    TrangThai       NVARCHAR(30)   NOT NULL,
    LyDoHuy         NVARCHAR(500)  NULL,
    TGHuy           DATETIME2(0)   NULL,
    DiemDanhGia     TINYINT        NULL,
    MaDK            VARCHAR(20)    NOT NULL,
    MaCN            VARCHAR(20)    NOT NULL,
    MaNV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_LICHHEN_PT PRIMARY KEY (MaLH)
);
GO

CREATE TABLE dbo.TONKHO (
    MaCN            VARCHAR(20)    NOT NULL,
    MaSP            VARCHAR(20)    NOT NULL,
    SoLuongTon      INT            NOT NULL,
    NguongToiThieu  INT            NOT NULL,
    CONSTRAINT PK_TONKHO PRIMARY KEY (MaCN, MaSP)
);
GO

CREATE TABLE dbo.NHATKY_TONKHO (
    MaNK            VARCHAR(20)    NOT NULL,
    LoaiThayDoi     NVARCHAR(30)   NOT NULL,
    SLThayDoi       INT            NOT NULL,
    ThoiDiem        DATETIME2(0)   NOT NULL,
    LyDo            NVARCHAR(500)  NOT NULL,
    MaCN            VARCHAR(20)    NOT NULL,
    MaSP            VARCHAR(20)    NOT NULL,
    MaHD            VARCHAR(20)    NULL,
    MaNV            VARCHAR(20)    NOT NULL,
    CONSTRAINT PK_NHATKY_TONKHO PRIMARY KEY (MaNK)
);
GO
