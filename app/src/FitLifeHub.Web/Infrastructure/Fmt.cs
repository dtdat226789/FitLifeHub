using System.Globalization;

namespace FitLifeHub.Web.Infrastructure;

public static class Fmt
{
    private static readonly CultureInfo Vi = new("vi-VN");
    public static string Vnd(decimal v) => v.ToString("N0", Vi) + " đ";
    public static string Vnd(decimal? v) => v is null ? "" : Vnd(v.Value);
    public static string Ngay(DateTime d) => d.ToString("dd/MM/yyyy", Vi);
    public static string Ngay(DateTime? d) => d is null ? "" : Ngay(d.Value);
    public static string NgayGio(DateTime d) => d.ToString("dd/MM/yyyy HH:mm", Vi);
    public static string NgayGio(DateTime? d) => d is null ? "" : NgayGio(d.Value);
    public static string Ms(double ms) => ms.ToString(ms < 10 ? "0.0" : "N0", Vi) + " ms";

    public static string TrangThaiCss(string tt) => tt switch
    {
        "Đang hoạt động" or "Đã thanh toán" or "Đã hoàn thành" or "Hiệu lực" => "bg-success",
        "Đã đặt" or "Chờ thanh toán" => "bg-primary",
        "Hủy" or "Đã hủy" or "Ngừng hoạt động" or "Hết hạn" or "Tạm ngưng" or "Tạm khóa" => "bg-secondary",
        _ => "bg-warning text-dark"
    };
}
