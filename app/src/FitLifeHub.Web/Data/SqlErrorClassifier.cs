namespace FitLifeHub.Web.Data;

public enum SqlErrorKind
{
    /// <summary>Lỗi nghiệp vụ do stored procedure chủ động ném (số lỗi >= 50000).</summary>
    Business,
    /// <summary>Không kết nối/đăng nhập được, hết thời gian chờ.</summary>
    Connection,
    /// <summary>Vi phạm ràng buộc dữ liệu (khóa, CHECK, FK) lọt qua kiểm tra của thủ tục.</summary>
    Constraint,
    /// <summary>Deadlock: có thể thử lại.</summary>
    Deadlock,
    /// <summary>Lỗi khác (lỗi lập trình, thiếu thủ tục...).</summary>
    Other
}

public static class SqlErrorClassifier
{
    // Các số lỗi kết nối thường gặp của SQL Server / SqlClient
    private static readonly HashSet<int> ConnectionErrors = new()
    {
        -2,     // Timeout
        -1,     // Lỗi kết nối chung
        2, 53,  // Không tìm thấy server
        258,    // Hết thời gian chờ mạng
        233, 10053, 10054, 10060, 10061, 11001, 40613,
        4060,   // Không mở được CSDL
        18456,  // Đăng nhập thất bại
        18452
    };

    private static readonly HashSet<int> ConstraintErrors = new() { 547, 2601, 2627, 515, 8152, 2628 };

    public static SqlErrorKind Classify(int number) => number switch
    {
        >= 50000 => SqlErrorKind.Business,
        1205 => SqlErrorKind.Deadlock,
        _ when ConnectionErrors.Contains(number) => SqlErrorKind.Connection,
        _ when ConstraintErrors.Contains(number) => SqlErrorKind.Constraint,
        _ => SqlErrorKind.Other
    };

    /// <summary>Thông báo khi lỗi xảy ra ngay lúc mở kết nối (mọi số lỗi đều coi là lỗi kết nối).</summary>
    public static string OpenFailureMessage(int number) =>
        Classify(number) == SqlErrorKind.Connection
            ? FriendlyMessage(number)
            : "Không kết nối được SQL Server. Kiểm tra SQL Server đang chạy, tên server/cổng và chuỗi kết nối.";

    /// <summary>Thông báo thân thiện cho các lỗi không phải nghiệp vụ.</summary>
    public static string FriendlyMessage(int number) => Classify(number) switch
    {
        SqlErrorKind.Connection when number == 18456 => "Đăng nhập SQL Server thất bại. Kiểm tra tên đăng nhập/mật khẩu trong chuỗi kết nối.",
        SqlErrorKind.Connection when number == 4060 => "Không mở được cơ sở dữ liệu. Kiểm tra CSDL đã được tạo và tên CSDL trong chuỗi kết nối.",
        SqlErrorKind.Connection when number == -2 => "Truy vấn hoặc kết nối quá thời gian chờ.",
        SqlErrorKind.Connection => "Không kết nối được SQL Server. Kiểm tra SQL Server đang chạy và chuỗi kết nối.",
        SqlErrorKind.Constraint => "Dữ liệu vi phạm ràng buộc của cơ sở dữ liệu (trùng khóa, sai khóa ngoại hoặc giá trị không hợp lệ).",
        SqlErrorKind.Deadlock => "Giao dịch bị xung đột với giao dịch khác (deadlock). Vui lòng thử lại.",
        _ => "Có lỗi khi thực thi lệnh trên cơ sở dữ liệu."
    };
}
