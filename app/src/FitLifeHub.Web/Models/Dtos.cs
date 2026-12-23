// Các lớp nhận kết quả từ stored procedure. Tên thuộc tính trùng tên cột trả về.
namespace FitLifeHub.Web.Models;

public class ChiNhanh { public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public string DiaChi { get; set; } = ""; public string SDT { get; set; } = ""; public TimeSpan GioMoCua { get; set; } public TimeSpan GioDongCua { get; set; } public int SucChua { get; set; } }
public class ThietBi { public string MaTB { get; set; } = ""; public string LoaiTB { get; set; } = ""; public string ViTri { get; set; } = ""; public string TrangThai { get; set; } = ""; public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; }
public class NhanVienItem { public string MaNV { get; set; } = ""; public string HoTen { get; set; } = ""; public string? SDT { get; set; } public string ChucVu { get; set; } = ""; public string? MaCN { get; set; } public string? TenCN { get; set; } }
public class GoiDichVu { public string MaGoi { get; set; } = ""; public string TenGoi { get; set; } = ""; public int ThoiHan { get; set; } public int SoBuoiPT { get; set; } public decimal GiaTien { get; set; } public string NhomDV { get; set; } = ""; }
public class SanPhamItem { public string MaSP { get; set; } = ""; public string TenSP { get; set; } = ""; public string LoaiSP { get; set; } = ""; public decimal GiaBan { get; set; } public int SoLuongTon { get; set; } }

public class HoiVienItem
{
    public string MaHV { get; set; } = ""; public string HoTen { get; set; } = ""; public string SDT { get; set; } = ""; public string CCCD { get; set; } = "";
    public string? Email { get; set; } public string GioiTinh { get; set; } = ""; public DateTime NgaySinh { get; set; } public DateTime NgayDangKy { get; set; }
    public string TrangThai { get; set; } = ""; public string? TenHang { get; set; } public int? DiemThuong { get; set; } public decimal? TongChiTieu12T { get; set; }
}
public class GoiConHieuLuc { public string MaDK { get; set; } = ""; public string TenGoi { get; set; } = ""; public string NhomDV { get; set; } = ""; public DateTime NgayBatDau { get; set; } public DateTime NgayHetHan { get; set; } public int SoBuoiPT { get; set; } public int SoBuoiConLai { get; set; } public string TrangThai { get; set; } = ""; }
public class CheckInLog { public string MaCheckIn { get; set; } = ""; public DateTime TGVao { get; set; } public DateTime? TGRa { get; set; } public bool TuDongDong { get; set; } public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public string MaTB { get; set; } = ""; public string MaDK { get; set; } = ""; }
public class LichPtItem { public string MaLH { get; set; } = ""; public DateTime TGBatDau { get; set; } public DateTime TGKetThuc { get; set; } public string TrangThai { get; set; } = ""; public byte? DiemDanhGia { get; set; } public string? LyDoHuy { get; set; } public string MaNV { get; set; } = ""; public string HLV { get; set; } = ""; public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public string MaDK { get; set; } = ""; }

public class CheckInResult { public string MaCheckIn { get; set; } = ""; public DateTime TGVao { get; set; } public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public string MaDK { get; set; } = ""; public string? GoiDung { get; set; } public DateTime NgayHetHan { get; set; } }
public class CheckOutResult { public string MaCheckIn { get; set; } = ""; public DateTime TGVao { get; set; } public DateTime TGRa { get; set; } public int SoPhut { get; set; } }
public class HoiVienMau { public string MaHV { get; set; } = ""; public string HoTen { get; set; } = ""; public string NhomDV { get; set; } = ""; public DateTime NgayHetHan { get; set; } public string CNMua { get; set; } = ""; public string? MaTBGoiY { get; set; } }

public class GoiPtConBuoi { public string MaDK { get; set; } = ""; public string TenGoi { get; set; } = ""; public DateTime NgayBatDau { get; set; } public DateTime NgayHetHan { get; set; } public int SoBuoiPT { get; set; } public int SoBuoiConLai { get; set; } public string CNMua { get; set; } = ""; }
public class LichHlvItem { public string MaLH { get; set; } = ""; public DateTime TGBatDau { get; set; } public DateTime TGKetThuc { get; set; } public string TrangThai { get; set; } = ""; public string MaHV { get; set; } = ""; public string HoiVien { get; set; } = ""; public string MaCN { get; set; } = ""; }
public class DatLichResult { public string MaLH { get; set; } = ""; public int SoBuoiConLai { get; set; } }
public class HuyLichResult { public string MaLH { get; set; } = ""; public bool HoanBuoi { get; set; } }

public class HoaDonTaoResult { public string MaHD { get; set; } = ""; public string MaCN { get; set; } = ""; public decimal TamTinh { get; set; } public decimal GiamGia { get; set; } public decimal TongTien { get; set; } }
public class HoaDonHeader { public string MaHD { get; set; } = ""; public DateTime NgayLap { get; set; } public decimal GiamGia { get; set; } public decimal TongTien { get; set; } public string TrangThai { get; set; } = ""; public string? MaHV { get; set; } public string? HoiVien { get; set; } public string MaNV { get; set; } = ""; public string NhanVien { get; set; } = ""; public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; }
public class HoaDonLine { public int STT { get; set; } public string? MaGoi { get; set; } public string? MaSP { get; set; } public string Ten { get; set; } = ""; public int SoLuong { get; set; } public decimal DonGia { get; set; } public decimal ThanhTien { get; set; } }
public class ThanhToanResult { public string MaHD { get; set; } = ""; public decimal TongTien { get; set; } public int DiemCong { get; set; } public int? DiemThuong { get; set; } public decimal? TongChiTieu12T { get; set; } public string? HangCu { get; set; } public string? HangMoi { get; set; } }

public class DoanhThuRow { public string Ky { get; set; } = ""; public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public int SoHoaDon { get; set; } public decimal DoanhThu { get; set; } }
public class LapDayRow { public int Gio { get; set; } public string KhungGio { get; set; } = ""; public int SoLuotVao { get; set; } public int SoCoMat { get; set; } public int SucChua { get; set; } public decimal TyLeLapDay { get; set; } }
public class PhanBoHangRow { public string TenHang { get; set; } = ""; public int SoHoiVien { get; set; } public decimal TyLe { get; set; } }
public class GoiDoanhThuRow { public string MaGoi { get; set; } = ""; public string TenGoi { get; set; } = ""; public string NhomDV { get; set; } = ""; public int SoLuotBan { get; set; } public decimal DoanhThu { get; set; } }
public class TonKhoRow { public string MaSP { get; set; } = ""; public string TenSP { get; set; } = ""; public string LoaiSP { get; set; } = ""; public int SoLuongTon { get; set; } public int NguongToiThieu { get; set; } public bool CanhBao { get; set; } }
public class SapHetHanRow { public string MaHV { get; set; } = ""; public string HoTen { get; set; } = ""; public string SDT { get; set; } = ""; public string MaDK { get; set; } = ""; public string NhomDV { get; set; } = ""; public DateTime NgayHetHan { get; set; } public int SoNgayConLai { get; set; } }

public class LichSuCongTacRow { public string MaNV { get; set; } = ""; public string HoTen { get; set; } = ""; public string ChucVu { get; set; } = ""; public DateTime TuNgay { get; set; } public DateTime? DenNgay { get; set; } public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; }
public class LichBiAnhHuong { public string MaLH { get; set; } = ""; public DateTime TGBatDau { get; set; } public DateTime TGKetThuc { get; set; } public string MaHV { get; set; } = ""; public string HoiVien { get; set; } = ""; public string MaCN { get; set; } = ""; }
public class HoaHongRow { public string MaNV { get; set; } = ""; public string HoTen { get; set; } = ""; public string MaCN { get; set; } = ""; public string TenCN { get; set; } = ""; public int SoBuoi { get; set; } public decimal HoaHong { get; set; } }

public class DemoSlot { public string MaNV { get; set; } = ""; public string MaCN { get; set; } = ""; public DateTime TGBatDau { get; set; } public DateTime TGKetThuc { get; set; } }
public class DemoGoi { public string MaDK { get; set; } = ""; public string MaHV { get; set; } = ""; }
