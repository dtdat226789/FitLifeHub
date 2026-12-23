using System.Data;
using Dapper;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;

namespace FitLifeHub.Web.Services;

/// <summary>Danh mục dùng cho các ô chọn trên giao diện.</summary>
public sealed class DanhMucService(ProcRunner db)
{
    public Task<List<ChiNhanh>> ChiNhanhAsync() => db.QueryAsync<ChiNhanh>("dbo.sp_DanhMuc_ChiNhanh");
    public Task<List<ThietBi>> ThietBiAsync(string? maCN = null) => db.QueryAsync<ThietBi>("dbo.sp_DanhMuc_ThietBi", new { MaCN = maCN });
    public Task<List<NhanVienItem>> HlvAsync(string maCN, DateTime? ngay = null) => db.QueryAsync<NhanVienItem>("dbo.sp_DanhMuc_HLV", new { MaCN = maCN, Ngay = ngay?.Date });
    public Task<List<NhanVienItem>> NhanVienLapHdAsync(string maCN) => db.QueryAsync<NhanVienItem>("dbo.sp_DanhMuc_NhanVienLapHD", new { MaCN = maCN });
    public Task<List<NhanVienItem>> NhanVienAsync(string? chucVu = null) => db.QueryAsync<NhanVienItem>("dbo.sp_DanhMuc_NhanVien", new { ChucVu = chucVu });
    public Task<List<GoiDichVu>> GoiDichVuAsync() => db.QueryAsync<GoiDichVu>("dbo.sp_DanhMuc_GoiDichVu");
    public Task<List<SanPhamItem>> SanPhamAsync(string maCN) => db.QueryAsync<SanPhamItem>("dbo.sp_DanhMuc_SanPham", new { MaCN = maCN });
}

public sealed class HoiVienService(ProcRunner db)
{
    public Task<List<HoiVienItem>> TimKiemAsync(string? tuKhoa, int top = 50) =>
        db.QueryAsync<HoiVienItem>("dbo.sp_HoiVien_TimKiem", new { TuKhoa = tuKhoa, Top = top });

    public Task<(HoiVienItem? HoiVien, List<GoiConHieuLuc> Goi)> ChiTietAsync(string maHV) =>
        db.QueryMultipleAsync("dbo.sp_HoiVien_ChiTiet", new { MaHV = maHV }, async g =>
            (await g.ReadFirstOrDefaultAsync<HoiVienItem>(), (await g.ReadAsync<GoiConHieuLuc>()).AsList()));

    public async Task<string> ThemAsync(HoiVienForm f) =>
        (await db.QuerySingleAsync<string>("dbo.sp_HoiVien_Them", new
        {
            f.HoTen, f.CCCD, f.SDT, f.Email, f.GioiTinh, NgaySinh = f.NgaySinh!.Value.Date
        }))!;

    public Task<int> CapNhatAsync(HoiVienForm f) =>
        db.QuerySingleAsync<int>("dbo.sp_HoiVien_CapNhat", new
        {
            f.MaHV, f.HoTen, f.SDT, f.Email, f.GioiTinh, NgaySinh = f.NgaySinh!.Value.Date, f.TrangThai
        });

    public Task<(List<CheckInLog> CheckIn, List<LichPtItem> LichPT)> LichSuAsync(string maHV, DateTime? tu, DateTime? den) =>
        db.QueryMultipleAsync("dbo.sp_HoiVien_LichSu", new { MaHV = maHV, TuNgay = tu?.Date, DenNgay = den?.Date }, async g =>
            ((await g.ReadAsync<CheckInLog>()).AsList(), (await g.ReadAsync<LichPtItem>()).AsList()));
}

public sealed class CheckInService(ProcRunner db)
{
    public Task<CheckInResult?> CheckInAsync(string maHV, string maTB, DateTime? thoiDiem = null, DbTarget? target = null) =>
        db.QuerySingleAsync<CheckInResult>("dbo.sp_CheckIn", new { MaHV = maHV, MaTB = maTB, ThoiDiem = thoiDiem }, target);

    public Task<CheckOutResult?> CheckOutAsync(string maHV, DateTime? thoiDiem = null, DbTarget? target = null) =>
        db.QuerySingleAsync<CheckOutResult>("dbo.sp_CheckOut", new { MaHV = maHV, ThoiDiem = thoiDiem }, target);

    public Task<List<HoiVienMau>> HoiVienMauAsync(int top = 20, DbTarget? target = null) =>
        db.QueryAsync<HoiVienMau>("dbo.sp_Demo_HoiVienMau", new { Top = top }, target);
}

public sealed class LichPtService(ProcRunner db)
{
    public Task<List<GoiPtConBuoi>> GoiConBuoiAsync(string maHV) => db.QueryAsync<GoiPtConBuoi>("dbo.sp_LichPT_GoiConBuoi", new { MaHV = maHV });
    public Task<List<LichHlvItem>> LichHlvAsync(string maNV, DateTime ngay) => db.QueryAsync<LichHlvItem>("dbo.sp_LichPT_LichHLV", new { MaNV = maNV, Ngay = ngay.Date });

    public Task<DatLichResult?> DatLichAsync(string maDK, string maNV, string maCN, DateTime tgBatDau, int soPhut = 60, int delayMs = 0, DbTarget? target = null) =>
        db.QuerySingleAsync<DatLichResult>("dbo.sp_DatLichPT",
            new { MaDK = maDK, MaNV = maNV, MaCN = maCN, TGBatDau = tgBatDau, SoPhut = soPhut, DelayMs = delayMs }, target);

    public Task<HuyLichResult?> HuyAsync(string maLH, string lyDo) => db.QuerySingleAsync<HuyLichResult>("dbo.sp_HuyLichPT", new { MaLH = maLH, LyDo = lyDo });
    public Task<int> HoanThanhAsync(string maLH) => db.ExecuteAsync("dbo.sp_HoanThanhLichPT", new { MaLH = maLH });
    public Task<int> DanhGiaAsync(string maLH, byte diem) => db.ExecuteAsync("dbo.sp_DanhGiaLichPT", new { MaLH = maLH, Diem = diem });
}

public sealed record DongHoaDon(string? MaGoi, string? MaSP, int SoLuong);

public sealed class HoaDonService(ProcRunner db)
{
    public Task<HoaDonTaoResult?> TaoAsync(string maNV, string? maHV, decimal giamGia, IEnumerable<DongHoaDon> dong, DbTarget? target = null)
    {
        var tvp = new DataTable();
        tvp.Columns.Add("MaGoi", typeof(string));
        tvp.Columns.Add("MaSP", typeof(string));
        tvp.Columns.Add("SoLuong", typeof(int));
        foreach (var d in dong) tvp.Rows.Add((object?)d.MaGoi ?? DBNull.Value, (object?)d.MaSP ?? DBNull.Value, d.SoLuong);

        return db.QuerySingleAsync<HoaDonTaoResult>("dbo.sp_HoaDon_Tao", new
        {
            MaNV = maNV, MaHV = maHV, GiamGia = giamGia, ChiTiet = tvp.AsTableValuedParameter("dbo.tt_ChiTietHoaDon")
        }, target);
    }

    public Task<ThanhToanResult?> ThanhToanAsync(string maHD, string hinhThuc, string? maGiaoDich, DbTarget? target = null) =>
        db.QuerySingleAsync<ThanhToanResult>("dbo.sp_ThanhToanHoaDon", new { MaHD = maHD, HinhThuc = hinhThuc, MaGiaoDich = maGiaoDich }, target);

    public Task<(HoaDonHeader? Header, List<HoaDonLine> Lines)> ChiTietAsync(string maHD) =>
        db.QueryMultipleAsync("dbo.sp_HoaDon_ChiTiet", new { MaHD = maHD }, async g =>
            (await g.ReadFirstOrDefaultAsync<HoaDonHeader>(), (await g.ReadAsync<HoaDonLine>()).AsList()));
}

public sealed class BaoCaoService(ProcRunner db)
{
    public Task<List<DoanhThuRow>> DoanhThuAsync(string? maCN, DateTime tu, DateTime den, string kieuNhom, DbTarget? target = null) =>
        db.QueryAsync<DoanhThuRow>("dbo.sp_BaoCao_DoanhThu", new { MaCN = maCN, TuNgay = tu.Date, DenNgay = den.Date, KieuNhom = kieuNhom }, target);
    public Task<List<LapDayRow>> LapDayAsync(string maCN, DateTime ngay) => db.QueryAsync<LapDayRow>("dbo.sp_BaoCao_LapDayTheoGio", new { MaCN = maCN, Ngay = ngay.Date });
    public Task<List<PhanBoHangRow>> PhanBoHangAsync() => db.QueryAsync<PhanBoHangRow>("dbo.sp_BaoCao_PhanBoHang");
    public Task<List<GoiDoanhThuRow>> GoiDoanhThuCaoAsync(int soThang, int top) => db.QueryAsync<GoiDoanhThuRow>("dbo.sp_BaoCao_GoiDoanhThuCao", new { SoThang = soThang, Top = top });
    public Task<List<TonKhoRow>> TonKhoAsync(string maCN) => db.QueryAsync<TonKhoRow>("dbo.sp_BaoCao_TonKho", new { MaCN = maCN });
    public Task<List<SapHetHanRow>> SapHetHanAsync(string maCN, int soNgay) => db.QueryAsync<SapHetHanRow>("dbo.sp_BaoCao_HoiVienSapHetHan", new { MaCN = maCN, SoNgay = soNgay });
}

public sealed class NhanSuService(ProcRunner db)
{
    public Task<List<LichSuCongTacRow>> LichSuCongTacAsync(string maNV) => db.QueryAsync<LichSuCongTacRow>("dbo.sp_NhanSu_LichSuCongTac", new { MaNV = maNV });
    public Task<List<LichBiAnhHuong>> DieuChuyenAsync(string maNV, string maCNMoi, DateTime ngayHieuLuc) =>
        db.QueryAsync<LichBiAnhHuong>("dbo.sp_NhanSu_DieuChuyen", new { MaNV = maNV, MaCNMoi = maCNMoi, NgayHieuLuc = ngayHieuLuc.Date });
    public Task<List<HoaHongRow>> HoaHongAsync(int nam, int thang, string? maCN, DbTarget? target = null) =>
        db.QueryAsync<HoaHongRow>("dbo.sp_TinhHoaHong", new { Nam = nam, Thang = thang, MaCN = maCN }, target);
}
