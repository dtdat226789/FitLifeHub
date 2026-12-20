namespace FitLifeHub.Web.Data;

public sealed record SqlCallEntry(string Procedure, DbTarget Target, long ElapsedMs, int? Rows, bool Success, string? Error);

/// <summary>Ghi lại các lệnh SQL đã gọi trong một request để hiển thị thời gian phản hồi trên giao diện.</summary>
public sealed class SqlCallLog
{
    private readonly List<SqlCallEntry> _entries = new();
    private readonly object _lock = new();

    public IReadOnlyList<SqlCallEntry> Entries
    {
        get { lock (_lock) return _entries.ToList(); }
    }

    public void Add(SqlCallEntry e)
    {
        lock (_lock) _entries.Add(e);
    }
}
