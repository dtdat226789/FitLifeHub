using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Báo cáo cấp chi nhánh và toàn hệ thống (KB8, KB9 - tần suất thấp, dữ liệu lớn).</summary>
public class BaoCaoController(BaoCaoService baoCao, DanhMucService danhMuc) : AppController
{
    public async Task<IActionResult> DoanhThu(string? maCN, DateTime? tu, DateTime? den, string kieu = "THANG")
    {
        ViewBag.ChiNhanh = await danhMuc.ChiNhanhAsync();
        ViewBag.MaCN = maCN;
        ViewBag.Tu = tu ??= new DateTime(DateTime.Today.Year, 1, 1);
        ViewBag.Den = den ??= DateTime.Today;
        ViewBag.Kieu = kieu;
        if (tu > den)
        {
            Error("Từ ngày phải nhỏ hơn hoặc bằng đến ngày.");
            return View(new List<Models.DoanhThuRow>());
        }
        return View(await baoCao.DoanhThuAsync(string.IsNullOrEmpty(maCN) ? null : maCN, tu.Value, den.Value, kieu));
    }

    public async Task<IActionResult> LapDay(string? maCN = null, DateTime? ngay = null)
    {
        var dsCN = await danhMuc.ChiNhanhAsync();
        ViewBag.ChiNhanh = dsCN;
        maCN ??= dsCN.FirstOrDefault()?.MaCN ?? "";
        ViewBag.MaCN = maCN;
        ViewBag.Ngay = ngay ??= DateTime.Today.AddDays(-1);
        return View(await baoCao.LapDayAsync(maCN, ngay.Value));
    }

    public async Task<IActionResult> HeThong(int soThang = 6)
    {
        ViewBag.SoThang = soThang;
        ViewBag.PhanBoHang = await baoCao.PhanBoHangAsync();
        ViewBag.GoiDoanhThu = await baoCao.GoiDoanhThuCaoAsync(soThang, 10);
        return View();
    }

    public async Task<IActionResult> ChiNhanh(string? maCN = null, int soNgay = 14)
    {
        var dsCN = await danhMuc.ChiNhanhAsync();
        ViewBag.ChiNhanh = dsCN;
        maCN ??= dsCN.FirstOrDefault()?.MaCN ?? "";
        ViewBag.MaCN = maCN;
        ViewBag.SoNgay = soNgay;
        ViewBag.TonKho = await baoCao.TonKhoAsync(maCN);
        ViewBag.SapHetHan = await baoCao.SapHetHanAsync(maCN, soNgay);
        return View();
    }
}
