using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Nhân sự: lịch sử công tác, điều chuyển, hoa hồng HLV (KB10 - tần suất thấp).</summary>
public class NhanSuController(NhanSuService nhanSu, DanhMucService danhMuc) : AppController
{
    public async Task<IActionResult> Index(string? chucVu)
    {
        ViewBag.ChucVu = chucVu;
        var tatCa = await danhMuc.NhanVienAsync(null);
        ViewBag.ChucVus = tatCa.Select(n => n.ChucVu).Distinct().OrderBy(c => c).ToList();
        return View(string.IsNullOrEmpty(chucVu) ? tatCa : tatCa.Where(n => n.ChucVu == chucVu).ToList());
    }

    public async Task<IActionResult> LichSu(string id)
    {
        ViewBag.MaNV = id;
        ViewBag.ChiNhanh = await danhMuc.ChiNhanhAsync();
        return View(await nhanSu.LichSuCongTacAsync(id));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> DieuChuyen(DieuChuyenForm form)
    {
        if (!ModelState.IsValid)
        {
            Error(string.Join(" ", ModelState.Values.SelectMany(v => v.Errors).Select(e => e.ErrorMessage)));
            return RedirectToAction(nameof(LichSu), new { id = form.MaNV });
        }
        try
        {
            var bi = await nhanSu.DieuChuyenAsync(form.MaNV, form.MaCNMoi, form.NgayHieuLuc!.Value);
            Success($"Đã điều chuyển {form.MaNV} sang {form.MaCNMoi} từ {form.NgayHieuLuc:dd/MM/yyyy}. "
                    + (bi.Count > 0 ? $"Có {bi.Count} lịch PT tại chi nhánh cũ cần xử lý." : "Không có lịch PT nào bị ảnh hưởng."));
            TempData["LichBiAnhHuong"] = System.Text.Json.JsonSerializer.Serialize(bi);
        }
        catch (Data.BusinessRuleException ex) { Error(ex.Message); }
        return RedirectToAction(nameof(LichSu), new { id = form.MaNV });
    }

    public async Task<IActionResult> HoaHong(int? nam, int? thang, string? maCN)
    {
        var mac = DateTime.Today.AddMonths(-2);
        ViewBag.Nam = nam ??= mac.Year;
        ViewBag.Thang = thang ??= mac.Month;
        ViewBag.MaCN = maCN;
        ViewBag.ChiNhanh = await danhMuc.ChiNhanhAsync();
        return View(await nhanSu.HoaHongAsync(nam.Value, thang.Value, string.IsNullOrEmpty(maCN) ? null : maCN));
    }
}
