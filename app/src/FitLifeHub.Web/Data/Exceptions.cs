namespace FitLifeHub.Web.Data;

/// <summary>Lỗi nghiệp vụ do stored procedure ném ra (THROW 50xxx). Thông báo hiển thị nguyên văn cho người dùng.</summary>
public sealed class BusinessRuleException : Exception
{
    public int ErrorNumber { get; }

    public BusinessRuleException(int errorNumber, string message, Exception? inner = null) : base(message, inner)
        => ErrorNumber = errorNumber;
}

/// <summary>Không kết nối được SQL Server hoặc CSDL (sai chuỗi kết nối, server tắt, hết thời gian chờ...).</summary>
public sealed class DatabaseUnavailableException : Exception
{
    public DbTarget Target { get; }

    public DatabaseUnavailableException(DbTarget target, string message, Exception? inner = null) : base(message, inner)
        => Target = target;
}
