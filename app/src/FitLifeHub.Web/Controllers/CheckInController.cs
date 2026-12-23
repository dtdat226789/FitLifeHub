using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Màn hình giả lập cửa quay check-in/check-out (KB3, KB4 - tần suất cao).</summary>
public class CheckInController(CheckInService checkIn, DanhMucService danhMuc) : AppController
{
    private async Task LoadAsync()
    {
        ViewBag.ThietBi = await danhMuc.ThietBiAsync();
        ViewBag.Mau = await checkIn.HoiVienMauAsync(10);
    }

    public async Task<IActionResult> Index(string? maHV, string? maTB)
    {
        await LoadAsync();
        return View(new CheckInForm { MaHV = maHV ?? "", MaTB = maTB ?? "" });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Vao(CheckInForm form)
    {
        if (ModelState.IsValid)
        {
            CheckInResult? r = null;
            if (await TryRunAsync(async () => r = await checkIn.CheckInAsync(form.MaHV.Trim(), form.MaTB, form.ThoiDiem)))
                ViewBag.KetQuaVao = r;
        }
        await LoadAsync();
        return View("Index", form);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Ra(CheckInForm form)
    {
        ModelState.Remove(nameof(CheckInForm.MaTB));
        if (ModelState.IsValid)
        {
            CheckOutResult? r = null;
            if (await TryRunAsync(async () => r = await checkIn.CheckOutAsync(form.MaHV.Trim(), form.ThoiDiem)))
                ViewBag.KetQuaRa = r;
        }
        await LoadAsync();
        return View("Index", form);
    }
}
