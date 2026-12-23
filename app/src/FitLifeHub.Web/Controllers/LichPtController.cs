using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Đặt / hủy / hoàn thành / đánh giá lịch PT (KB5, KB6).</summary>
public class LichPtController(LichPtService lich, DanhMucService danhMuc, HoiVienService hoiVien) : AppController
{
    public async Task<IActionResult> Index(DatLichForm form)
    {
        ModelState.Clear();
        form.Ngay ??= DateTime.Today.AddDays(1);
        ViewBag.ChiNhanh = await danhMuc.ChiNhanhAsync();
        if (!string.IsNullOrWhiteSpace(form.MaHV))
        {
            form.MaHV = form.MaHV.Trim();
            var goi = await lich.GoiConBuoiAsync(form.MaHV);
            ViewBag.Goi = goi;
            if (string.IsNullOrEmpty(form.MaCN) && goi.Count > 0) form.MaCN = goi[0].CNMua;
            var (_, lichHv) = await hoiVien.LichSuAsync(form.MaHV, DateTime.Today.AddDays(-7), DateTime.Today);
            ViewBag.LichHV = lichHv.Where(l => l.TGBatDau >= DateTime.Today.AddDays(-7)).OrderBy(l => l.TGBatDau).ToList();
        }
        if (!string.IsNullOrEmpty(form.MaCN))
            ViewBag.HLV = await danhMuc.HlvAsync(form.MaCN, form.Ngay);
        if (!string.IsNullOrEmpty(form.MaNV))
            ViewBag.LichHLV = await lich.LichHlvAsync(form.MaNV, form.Ngay.Value);
        return View(form);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Dat(DatLichForm form)
    {
        if (!ModelState.IsValid)
        {
            Error(string.Join(" ", ModelState.Values.SelectMany(v => v.Errors).Select(e => e.ErrorMessage)));
            return RedirectToAction(nameof(Index), Route(form));
        }
        var tg = form.Ngay!.Value.Date.AddHours(form.Gio!.Value);
        try
        {
            var r = await lich.DatLichAsync(form.MaDK, form.MaNV, form.MaCN, tg, form.SoPhut);
            Success($"Đặt lịch thành công (mã lịch {r!.MaLH}) lúc {tg:HH:mm dd/MM/yyyy}. Gói còn {r.SoBuoiConLai} buổi.");
        }
        catch (Data.BusinessRuleException ex)
        {
            Error(ex.Message);
        }
        return RedirectToAction(nameof(Index), Route(form));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Huy(string maLH, string lyDo, string maHV)
    {
        try
        {
            var r = await lich.HuyAsync(maLH, lyDo);
            Success(r!.HoanBuoi ? $"Đã hủy lịch {maLH} và hoàn lại 1 buổi." : $"Đã hủy lịch {maLH}. Hủy muộn (dưới 4 giờ) nên không hoàn buổi.");
        }
        catch (Data.BusinessRuleException ex) { Error(ex.Message); }
        return RedirectToAction(nameof(Index), new { maHV });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> HoanThanh(string maLH, string maHV)
    {
        try { await lich.HoanThanhAsync(maLH); Success($"Đã xác nhận hoàn thành lịch {maLH}."); }
        catch (Data.BusinessRuleException ex) { Error(ex.Message); }
        return RedirectToAction(nameof(Index), new { maHV });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> DanhGia(string maLH, byte diem, string maHV)
    {
        try { await lich.DanhGiaAsync(maLH, diem); Success($"Đã ghi nhận đánh giá {diem} sao cho lịch {maLH}."); }
        catch (Data.BusinessRuleException ex) { Error(ex.Message); }
        return RedirectToAction(nameof(Index), new { maHV });
    }

    private static object Route(DatLichForm f) => new { f.MaHV, f.MaDK, f.MaCN, Ngay = f.Ngay?.ToString("yyyy-MM-dd"), f.MaNV };
}
