using System.Data;
using System.Diagnostics;
using Dapper;
using Microsoft.Data.SqlClient;

namespace FitLifeHub.Web.Data;

/// <summary>
/// Điểm duy nhất ứng dụng gọi SQL Server: chỉ gọi stored procedure (CommandType.StoredProcedure),
/// đo thời gian phản hồi, và chuyển SqlException thành lỗi nghiệp vụ / lỗi kết nối.
/// </summary>
public sealed class ProcRunner
{
    private readonly IConfiguration _config;
    private readonly IDbTargetAccessor _target;
    private readonly SqlCallLog _log;
    private readonly ILogger<ProcRunner> _logger;

    public ProcRunner(IConfiguration config, IDbTargetAccessor target, SqlCallLog log, ILogger<ProcRunner> logger)
    {
        _config = config;
        _target = target;
        _log = log;
        _logger = logger;
    }

    public DbTarget CurrentTarget => _target.Current;

    public int CommandTimeoutSeconds => _config.GetValue("Database:CommandTimeoutSeconds", 60);

    public string GetConnectionString(DbTarget target) =>
        _config.GetConnectionString(target.ConnectionStringName())
        ?? throw new DatabaseUnavailableException(target,
            $"Chưa cấu hình chuỗi kết nối '{target.ConnectionStringName()}' trong appsettings.json.");

    public SqlConnection CreateConnection(DbTarget target) => new(GetConnectionString(target));

    public Task<List<T>> QueryAsync<T>(string proc, object? param = null, DbTarget? target = null, CancellationToken ct = default) =>
        RunAsync(proc, target, async conn =>
        {
            var rows = (await conn.QueryAsync<T>(Command(proc, param, ct))).AsList();
            return (rows, (int?)rows.Count);
        });

    public Task<T?> QuerySingleAsync<T>(string proc, object? param = null, DbTarget? target = null, CancellationToken ct = default) =>
        RunAsync(proc, target, async conn =>
        {
            var row = await conn.QueryFirstOrDefaultAsync<T>(Command(proc, param, ct));
            return (row, (int?)(row is null ? 0 : 1));
        });

    /// <summary>Thủ tục trả nhiều result set: <paramref name="read"/> đọc lần lượt từng tập.</summary>
    public Task<T> QueryMultipleAsync<T>(string proc, object? param, Func<SqlMapper.GridReader, Task<T>> read,
        DbTarget? target = null, CancellationToken ct = default) =>
        RunAsync(proc, target, async conn =>
        {
            using var grid = await conn.QueryMultipleAsync(Command(proc, param, ct));
            return (await read(grid), (int?)null);
        });

    public Task<int> ExecuteAsync(string proc, object? param = null, DbTarget? target = null, CancellationToken ct = default) =>
        RunAsync(proc, target, async conn =>
        {
            var n = await conn.ExecuteAsync(Command(proc, param, ct));
            return (n, (int?)n);
        });

    /// <summary>Mở kết nối; mọi lỗi ở bước này là lỗi kết nối (server tắt, sai cổng, sai mật khẩu, CSDL chưa tạo).</summary>
    private async Task OpenAsync(SqlConnection conn, DbTarget t, string proc, Stopwatch sw)
    {
        try
        {
            await conn.OpenAsync();
        }
        catch (SqlException ex)
        {
            var message = SqlErrorClassifier.OpenFailureMessage(ex.Number);
            _log.Add(new SqlCallEntry(proc, t, sw.ElapsedMilliseconds, null, false, message));
            _logger.LogWarning(ex, "Không mở được kết nối {Target}", t);
            throw new DatabaseUnavailableException(t, message, ex);
        }
    }

    private CommandDefinition Command(string proc, object? param, CancellationToken ct) =>
        new(proc, param, commandType: CommandType.StoredProcedure, commandTimeout: CommandTimeoutSeconds, cancellationToken: ct);

    private async Task<T> RunAsync<T>(string proc, DbTarget? target, Func<SqlConnection, Task<(T Result, int? Rows)>> body)
    {
        var t = target ?? _target.Current;
        var sw = Stopwatch.StartNew();
        try
        {
            await using var conn = CreateConnection(t);
            await OpenAsync(conn, t, proc, sw);
            var (result, rows) = await body(conn);
            sw.Stop();
            _log.Add(new SqlCallEntry(proc, t, sw.ElapsedMilliseconds, rows, true, null));
            return result;
        }
        catch (SqlException ex)
        {
            sw.Stop();
            var kind = SqlErrorClassifier.Classify(ex.Number);
            var message = kind == SqlErrorKind.Business ? ex.Message : SqlErrorClassifier.FriendlyMessage(ex.Number);
            _log.Add(new SqlCallEntry(proc, t, sw.ElapsedMilliseconds, null, false, message));
            switch (kind)
            {
                case SqlErrorKind.Business:
                    throw new BusinessRuleException(ex.Number, ex.Message, ex);
                case SqlErrorKind.Connection:
                    _logger.LogWarning(ex, "Lỗi kết nối {Target} khi gọi {Proc}", t, proc);
                    throw new DatabaseUnavailableException(t, message, ex);
                default:
                    _logger.LogError(ex, "Lỗi SQL {Number} khi gọi {Proc} trên {Target}", ex.Number, proc, t);
                    throw new BusinessRuleException(ex.Number, $"{message} (mã lỗi SQL {ex.Number})", ex);
            }
        }
        catch (InvalidOperationException ex) when (ex.InnerException is null && ex.Message.Contains("connection", StringComparison.OrdinalIgnoreCase))
        {
            _log.Add(new SqlCallEntry(proc, t, sw.ElapsedMilliseconds, null, false, ex.Message));
            throw new DatabaseUnavailableException(t, "Không mở được kết nối tới SQL Server.", ex);
        }
        catch (ArgumentException ex) when (ex.Source == "Microsoft.Data.SqlClient")
        {
            // Chuỗi kết nối sai cú pháp
            _log.Add(new SqlCallEntry(proc, t, sw.ElapsedMilliseconds, null, false, ex.Message));
            throw new DatabaseUnavailableException(t, "Chuỗi kết nối không hợp lệ: " + ex.Message, ex);
        }
    }
}
