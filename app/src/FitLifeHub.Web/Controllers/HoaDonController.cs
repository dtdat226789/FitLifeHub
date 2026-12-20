using FitLifeHub.Web.Models;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Lập hóa đơn và thanh toán (KB2 - tần suất cao).</summary>
public class HoaDonController(HoaDonService hoaDon, DanhMucService danhMuc) : AppController
{
    private async Task LoadAsync(HoaDonForm form)
    {
        ViewBag.ChiNhanh = await danhMuc.ChiNhanhAsync();
        ViewBag.Goi = await danhMuc.GoiDichVuAsync();
        if (!string.IsNullOrEmpty(form.MaCN))
        {
            ViewBag.NhanVien = await danhMuc.NhanVienLapHdAsync(form.MaCN);
            ViewBag.SanPham = await danhMuc.SanPhamAsync(form.MaCN);
        }
    }

    public async Task<IActionResult> Create(string? maCN, string? maHV)
    {
        var form = new HoaDonForm { MaCN = maCN ?? (await danhMuc.ChiNhanhAsync()).FirstOrDefault()?.MaCN ?? "", MaHV = maHV };
        await LoadAsync(form);
        return View(form);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(HoaDonForm form, string? doiChiNhanh)
    {
        if (doiChiNhanh is not null)
        {
            ModelState.Clear();
            form.MaNV = "";
            await LoadAsync(form);
            return View(form);
        }
        var dong = form.GoiChon.Where(g => !string.IsNullOrEmpty(g)).Select(g => new DongHoaDon(g, null, 1))
            .Concat(form.SanPham.Where(kv => kv.Value > 0).Select(kv => new DongHoaDon(null, kv.Key, kv.Value)))
            .ToList();
        if (dong.Count == 0) ModelState.AddModelError("", "Hóa đơn phải có ít nhất một gói hoặc một sản phẩm.");
        if (form.SanPham.Any(kv => kv.Value < 0 || kv.Value > 100)) ModelState.AddModelError("", "Số lượng sản phẩm phải từ 0 đến 100.");
        if (form.GoiChon.Count > 0 && string.IsNullOrWhiteSpace(form.MaHV))
            ModelState.AddModelError(nameof(form.MaHV), "Bán gói dịch vụ phải nhập mã hội viên.");

        HoaDonTaoResult? r = null;
        if (ModelState.IsValid && await TryRunAsync(async () => r = await hoaDon.TaoAsync(form.MaNV, form.MaHV?.Trim(), form.GiamGia, dong)))
        {
            Success($"Đã lập hóa đơn {r!.MaHD}, tổng tiền {r.TongTien:N0} đ. Chọn hình thức thanh toán.");
            return RedirectToAction(nameof(ThanhToan), new { id = r.MaHD });
        }
        await LoadAsync(form);
        return View(form);
    }

    public async Task<IActionResult> ThanhToan(string id)
    {
        var (header, lines) = await hoaDon.ChiTietAsync(id);
        ViewBag.Header = header;
        ViewBag.Lines = lines;
        return View(new ThanhToanForm { MaHD = id });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ThanhToan(ThanhToanForm form)
    {
        if (form.HinhThuc != "Tiền mặt" && string.IsNullOrWhiteSpace(form.MaGiaoDich))
            ModelState.AddModelError(nameof(form.MaGiaoDich), "Thanh toán VNPay/Thẻ phải có mã giao dịch.");
        ThanhToanResult? r = null;
        if (ModelState.IsValid && await TryRunAsync(async () => r = await hoaDon.ThanhToanAsync(form.MaHD, form.HinhThuc, form.MaGiaoDich)))
            ViewBag.KetQua = r;
        var (header, lines) = await hoaDon.ChiTietAsync(form.MaHD);
        ViewBag.Header = header;
        ViewBag.Lines = lines;
        return View(form);
    }
}
