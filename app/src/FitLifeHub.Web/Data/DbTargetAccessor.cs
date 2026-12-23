namespace FitLifeHub.Web.Data;

/// <summary>Đọc/ghi CSDL đang chọn (lưu trong cookie) cho request hiện tại.</summary>
public interface IDbTargetAccessor
{
    DbTarget Current { get; }
    void Set(DbTarget target);
}

public sealed class CookieDbTargetAccessor : IDbTargetAccessor
{
    public const string CookieName = "fitlife-db";
    private readonly IHttpContextAccessor _http;

    public CookieDbTargetAccessor(IHttpContextAccessor http) => _http = http;

    public DbTarget Current =>
        _http.HttpContext?.Request.Cookies.TryGetValue(CookieName, out var v) == true
        && Enum.TryParse<DbTarget>(v, true, out var t) ? t : DbTarget.Opt;

    public void Set(DbTarget target) =>
        _http.HttpContext?.Response.Cookies.Append(CookieName, target.ToString(),
            new CookieOptions { HttpOnly = true, IsEssential = true, SameSite = SameSiteMode.Lax, MaxAge = TimeSpan.FromDays(30) });
}
