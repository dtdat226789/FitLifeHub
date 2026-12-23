using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>So sánh hiệu năng / tính đúng đắn giữa FitLifeHub_Original và FitLifeHub.</summary>
public class DemoController(DemoService demo) : AppController
{
    public IActionResult Index() => View();

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CheckIn(int soLuot = 200, int songSong = 50)
    {
        soLuot = Math.Clamp(soLuot, 1, 2000);
        songSong = Math.Clamp(songSong, 1, 100);
        var kq = new List<BenchmarkResult>();
        foreach (var t in new[] { DbTarget.Base, DbTarget.Opt })
            kq.Add(await demo.CheckInAsync(t, soLuot, songSong));
        ViewBag.Title2 = "KB3 - Check-in giờ cao điểm";
        return View("Benchmark", kq);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ThanhToan(int soHoaDon = 20)
    {
        soHoaDon = Math.Clamp(soHoaDon, 1, 200);
        var kq = new List<BenchmarkResult>();
        foreach (var t in new[] { DbTarget.Base, DbTarget.Opt })
            kq.Add(await demo.ThanhToanAsync(t, soHoaDon));
        ViewBag.Title2 = "KB2 - Thanh toán và cập nhật hạng hội viên";
        return View("Benchmark", kq);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> DatLich(int soYeuCau = 20, int delayMs = 300)
    {
        soYeuCau = Math.Clamp(soYeuCau, 2, 50);
        delayMs = Math.Clamp(delayMs, 0, 3000);
        var kq = new List<OverbookingResult>();
        foreach (var t in new[] { DbTarget.Base, DbTarget.Opt })
            kq.Add(await demo.OverbookingAsync(t, soYeuCau, delayMs));
        ViewBag.DelayMs = delayMs;
        return View("DatLich", kq);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> BaoCao(int? nam, int? thang)
    {
        var mac = DateTime.Today.AddMonths(-2);
        nam ??= mac.Year; thang ??= mac.Month;
        var tu = DateTime.Today.AddMonths(-12);
        var model = new BaoCaoDemoModel { Nam = nam.Value, Thang = thang.Value, TuNgay = tu, DenNgay = DateTime.Today };
        foreach (var t in new[] { DbTarget.Base, DbTarget.Opt })
        {
            model.DoanhThu.Add(await demo.TimeQueryAsync<DoanhThuRow>(t, "dbo.sp_BaoCao_DoanhThu",
                new { MaCN = (string?)null, TuNgay = tu, DenNgay = DateTime.Today, KieuNhom = "THANG" }));
            model.HoaHong.Add(await demo.TimeQueryAsync<HoaHongRow>(t, "dbo.sp_TinhHoaHong",
                new { Nam = nam, Thang = thang, MaCN = (string?)null }));
        }
        return View("BaoCao", model);
    }
}

public sealed class BaoCaoDemoModel
{
    public int Nam { get; init; }
    public int Thang { get; init; }
    public DateTime TuNgay { get; init; }
    public DateTime DenNgay { get; init; }
    public List<TimedQuery<DoanhThuRow>> DoanhThu { get; } = new();
    public List<TimedQuery<HoaHongRow>> HoaHong { get; } = new();
}
