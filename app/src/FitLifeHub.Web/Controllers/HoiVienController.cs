using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

public class HoiVienController(HoiVienService hoiVien) : AppController
{
    // Tìm kiếm (KB1, tần suất trung bình)
    public async Task<IActionResult> Index(string? q)
    {
        ViewBag.Q = q;
        return View(await hoiVien.TimKiemAsync(q));
    }

    public async Task<IActionResult> Details(string id, DateTime? tu, DateTime? den)
    {
        var (hv, goi) = await hoiVien.ChiTietAsync(id);
        if (hv is null) return NotFound();
        var (checkIn, lich) = await hoiVien.LichSuAsync(id, tu, den);
        ViewBag.Goi = goi;
        ViewBag.CheckIn = checkIn;
        ViewBag.LichPT = lich;
        ViewBag.Tu = tu ?? DateTime.Today.AddMonths(-6);
        ViewBag.Den = den ?? DateTime.Today;
        return View(hv);
    }

    public IActionResult Create() => View("Form", new HoiVienForm { NgaySinh = new DateTime(2000, 1, 1) });

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(HoiVienForm form)
    {
        if (!ModelState.IsValid) return View("Form", form);
        string maHV = "";
        if (!await TryRunAsync(async () => maHV = await hoiVien.ThemAsync(form))) return View("Form", form);
        Success($"Đã đăng ký hội viên {maHV} - {form.HoTen}.");
        return RedirectToAction(nameof(Details), new { id = maHV });
    }

    public async Task<IActionResult> Edit(string id)
    {
        var (hv, _) = await hoiVien.ChiTietAsync(id);
        if (hv is null) return NotFound();
        return View("Form", new HoiVienForm
        {
            MaHV = hv.MaHV, HoTen = hv.HoTen, CCCD = hv.CCCD, SDT = hv.SDT, Email = hv.Email,
            GioiTinh = hv.GioiTinh, NgaySinh = hv.NgaySinh, TrangThai = hv.TrangThai
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(string id, HoiVienForm form)
    {
        form.MaHV = id;
        if (!ModelState.IsValid) return View("Form", form);
        if (!await TryRunAsync(() => hoiVien.CapNhatAsync(form))) return View("Form", form);
        Success($"Đã cập nhật hội viên {id}.");
        return RedirectToAction(nameof(Details), new { id });
    }
}
