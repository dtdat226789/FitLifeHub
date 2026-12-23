using System.Globalization;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Infrastructure;
using FitLifeHub.Web.Services;

var builder = WebApplication.CreateBuilder(args);

// Định dạng tiếng Việt (ngày dd/MM/yyyy, số 1.234.567)
var vi = new CultureInfo("vi-VN");
CultureInfo.DefaultThreadCurrentCulture = vi;
CultureInfo.DefaultThreadCurrentUICulture = vi;

builder.Services.AddControllersWithViews(o => o.Filters.Add<DatabaseExceptionFilter>());
builder.Services.AddHttpContextAccessor();
// Giữ nguyên chữ tiếng Việt trong HTML thay vì mã hóa &#x...;
builder.Services.Configure<Microsoft.Extensions.WebEncoders.WebEncoderOptions>(o =>
    o.TextEncoderSettings = new System.Text.Encodings.Web.TextEncoderSettings(System.Text.Unicode.UnicodeRanges.All));
builder.Services.AddScoped<IDbTargetAccessor, CookieDbTargetAccessor>();
builder.Services.AddScoped<SqlCallLog>();
builder.Services.AddScoped<ProcRunner>();
builder.Services.AddScoped<DanhMucService>();
builder.Services.AddScoped<HoiVienService>();
builder.Services.AddScoped<CheckInService>();
builder.Services.AddScoped<LichPtService>();
builder.Services.AddScoped<HoaDonService>();
builder.Services.AddScoped<BaoCaoService>();
builder.Services.AddScoped<NhanSuService>();
builder.Services.AddScoped<DemoService>();

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
}

app.UseRequestLocalization(new RequestLocalizationOptions
{
    DefaultRequestCulture = new Microsoft.AspNetCore.Localization.RequestCulture(vi),
    SupportedCultures = new[] { vi },
    SupportedUICultures = new[] { vi }
});
app.UseStaticFiles();
app.UseRouting();
app.UseAuthorization();

app.MapControllerRoute(name: "default", pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();

public partial class Program { }
