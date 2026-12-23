using System.Net;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Services;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace FitLifeHub.Tests;

/// <summary>
/// Chỉ chạy khi có biến môi trường FITLIFE_SQL, ví dụ:
///   FITLIFE_SQL="Server=localhost;User Id=sa;Password=...;TrustServerCertificate=True"
/// và đã tạo FitLifeHub + FitLifeHub_Original bằng script nhóm rồi chạy db-nhom/setup-app.
/// </summary>
public sealed class DbFactAttribute : FactAttribute
{
    public DbFactAttribute()
    {
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("FITLIFE_SQL")))
            Skip = "Chưa đặt FITLIFE_SQL: bỏ qua kiểm thử tích hợp với SQL Server.";
    }
}

public sealed class FitLifeFactory : WebApplicationFactory<Program>
{
    public string? OverrideBase { get; init; }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        var sql = Environment.GetEnvironmentVariable("FITLIFE_SQL") ?? "";
        builder.ConfigureAppConfiguration((_, cfg) => cfg.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["ConnectionStrings:FitLifeHub"] = sql + ";Database=FitLifeHub",
            ["ConnectionStrings:FitLifeHub_Original"] = OverrideBase ?? sql + ";Database=FitLifeHub_Original"
        }));
    }
}

public class IntegrationTests : IClassFixture<FitLifeFactory>
{
    private readonly FitLifeFactory _factory;
    public IntegrationTests(FitLifeFactory factory) => _factory = factory;

    private T Service<T>(IServiceScope scope) where T : notnull => scope.ServiceProvider.GetRequiredService<T>();

    [DbFact]
    public async Task All_main_pages_render()
    {
        var client = _factory.CreateClient();
        foreach (var url in new[] { "/", "/HoiVien", "/HoiVien?q=Nguyễn", "/HoiVien/Create", "/CheckIn", "/LichPt", "/HoaDon/Create",
                                    "/BaoCao/DoanhThu", "/BaoCao/LapDay", "/BaoCao/HeThong", "/BaoCao/ChiNhanh",
                                    "/NhanSu", "/NhanSu/HoaHong", "/Demo" })
        {
            var res = await client.GetAsync(url);
            Assert.True(res.StatusCode == HttpStatusCode.OK, $"{url} trả về {(int)res.StatusCode}");
        }
    }

    [DbFact]
    public async Task CheckIn_then_duplicate_is_rejected_then_checkout_on_both_databases()
    {
        using var scope = _factory.Services.CreateScope();
        var svc = Service<CheckInService>(scope);
        foreach (var t in new[] { DbTarget.Opt, DbTarget.Base })
        {
            var m = (await svc.HoiVienMauAsync(1, t)).Single();
            var at = DateTime.Today.AddHours(17);
            var r = await svc.CheckInAsync(m.MaHV, m.MaTBGoiY!, at, t);
            Assert.NotNull(r);
            var ex = await Assert.ThrowsAsync<BusinessRuleException>(() => svc.CheckInAsync(m.MaHV, m.MaTBGoiY!, at.AddMinutes(5), t));
            Assert.Equal(50106, ex.ErrorNumber);
            var o = await svc.CheckOutAsync(m.MaHV, at.AddMinutes(60), t);
            Assert.Equal(60, o!.SoPhut);
        }
    }

    [DbFact]
    public async Task CheckIn_outside_opening_hours_is_rejected()
    {
        using var scope = _factory.Services.CreateScope();
        var svc = Service<CheckInService>(scope);
        var m = (await svc.HoiVienMauAsync(1, DbTarget.Opt)).Single();
        var ex = await Assert.ThrowsAsync<BusinessRuleException>(() => svc.CheckInAsync(m.MaHV, m.MaTBGoiY!, DateTime.Today.AddHours(23), DbTarget.Opt));
        Assert.Equal(50104, ex.ErrorNumber);
    }

    [DbFact]
    public async Task Opt_prevents_overbooking_while_Base_does_not()
    {
        using var scope = _factory.Services.CreateScope();
        var demo = Service<DemoService>(scope);
        var opt = await demo.OverbookingAsync(DbTarget.Opt, 10, 200);
        Assert.Equal(1, opt.SoThanhCong);
        Assert.Equal(1, opt.SoLichTrongCSDL);
        var bas = await demo.OverbookingAsync(DbTarget.Base, 10, 200);
        Assert.True(bas.SoLichTrongCSDL > 1, "Base được kỳ vọng bị overbooking để minh họa vấn đề 2");
    }

    [DbFact]
    public async Task Duplicate_cccd_is_rejected_by_stored_procedure()
    {
        using var scope = _factory.Services.CreateScope();
        var svc = Service<HoiVienService>(scope);
        var existing = (await svc.TimKiemAsync("", 1)).Single();
        var ex = await Assert.ThrowsAsync<BusinessRuleException>(() => svc.ThemAsync(new FitLifeHub.Web.Models.HoiVienForm
        {
            HoTen = "Trùng CCCD", CCCD = existing.CCCD, SDT = "0999999999", GioiTinh = "Nam", NgaySinh = new DateTime(2000, 1, 1)
        }));
        Assert.Equal(50017, ex.ErrorNumber);
    }

    [DbFact]
    public async Task Unreachable_server_shows_friendly_503_page()
    {
        using var bad = new FitLifeFactory { OverrideBase = "Server=localhost,1499;Database=FitLifeHub_Original;User Id=sa;Password=x;TrustServerCertificate=True;Connect Timeout=2" };
        var client = bad.CreateClient();
        client.DefaultRequestHeaders.Add("Cookie", "fitlife-db=Base");
        var res = await client.GetAsync("/HoiVien");
        Assert.Equal(HttpStatusCode.ServiceUnavailable, res.StatusCode);
        Assert.Contains("Không kết nối được", await res.Content.ReadAsStringAsync());
    }
}
