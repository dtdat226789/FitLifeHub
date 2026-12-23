namespace FitLifeHub.Web.Data;

/// <summary>CSDL mà ứng dụng đang làm việc: bản tối ưu hoặc bản chưa tối ưu (để so sánh).</summary>
public enum DbTarget
{
    Opt,
    Base
}

public static class DbTargetExtensions
{
    public static string ConnectionStringName(this DbTarget t) => t == DbTarget.Opt ? "FitLifeHub" : "FitLifeHub_Original";

    public static string DisplayName(this DbTarget t) => t == DbTarget.Opt ? "Tối ưu (FitLifeHub)" : "Chưa tối ưu (FitLifeHub_Original)";
}
