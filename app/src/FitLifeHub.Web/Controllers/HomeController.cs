using System.Diagnostics;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

public sealed class KetNoiStatus
{
    public DbTarget Target { get; init; }
    public bool Ok { get; init; }
    public string Message { get; init; } = "";
    public int SoChiNhanh { get; init; }
    public long Ms { get; init; }
}

public class HomeController(ProcRunner db, IDbTargetAccessor targetAccessor) : AppController
{
    public async Task<IActionResult> Index()
    {
        var status = new List<KetNoiStatus>();
        foreach (var t in Enum.GetValues<DbTarget>())
        {
            var sw = Stopwatch.StartNew();
            try
            {
                var cn = await db.QueryAsync<ChiNhanh>("dbo.sp_DanhMuc_ChiNhanh", target: t);
                status.Add(new KetNoiStatus { Target = t, Ok = true, SoChiNhanh = cn.Count, Ms = sw.ElapsedMilliseconds, Message = "Kết nối thành công" });
            }
            catch (Exception ex) when (ex is DatabaseUnavailableException or BusinessRuleException)
            {
                status.Add(new KetNoiStatus { Target = t, Ok = false, Ms = sw.ElapsedMilliseconds, Message = ex.Message });
            }
        }
        return View(status);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public IActionResult ChonCSDL(DbTarget target, string? returnUrl)
    {
        targetAccessor.Set(target);
        Success($"Đã chuyển sang CSDL {target.DisplayName()}.");
        return LocalRedirect(Url.IsLocalUrl(returnUrl) ? returnUrl! : "/");
    }

    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error() => View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
}
