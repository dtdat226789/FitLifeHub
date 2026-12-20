using System.Collections.Concurrent;
using System.Data;
using System.Diagnostics;
using Dapper;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;
using Microsoft.Data.SqlClient;

namespace FitLifeHub.Web.Services;

public sealed class BenchmarkResult
{
    public DbTarget Target { get; init; }
    public string Name { get; init; } = "";
    public int Count { get; init; }
    public int Success { get; init; }
    public int Fail => Count - Success;
    public double AvgMs { get; init; }
    public double P50Ms { get; init; }
    public double P95Ms { get; init; }
    public double MaxMs { get; init; }
    public long TotalMs { get; init; }
    public Dictionary<string, int> Errors { get; init; } = new();
    public string? Note { get; init; }

    public static BenchmarkResult From(DbTarget t, string name, IReadOnlyCollection<(double Ms, string? Error)> calls, long totalMs, string? note = null)
    {
        var ok = calls.Where(c => c.Error is null).Select(c => c.Ms).OrderBy(x => x).ToList();
        double Pct(double p) => ok.Count == 0 ? 0 : ok[Math.Min(ok.Count - 1, (int)Math.Ceiling(p * ok.Count) - 1)];
        return new BenchmarkResult
        {
            Target = t, Name = name, Count = calls.Count, Success = ok.Count,
            AvgMs = ok.Count == 0 ? 0 : ok.Average(), P50Ms = Pct(0.50), P95Ms = Pct(0.95), MaxMs = ok.Count == 0 ? 0 : ok.Max(),
            TotalMs = totalMs, Note = note,
            Errors = calls.Where(c => c.Error is not null).GroupBy(c => c.Error!).ToDictionary(g => g.Key, g => g.Count())
        };
    }
}

public sealed class OverbookingResult
{
    public DbTarget Target { get; init; }
    public DemoSlot Slot { get; init; } = new();
    public int SoYeuCau { get; init; }
    public int SoThanhCong { get; init; }
    public int SoLichTrongCSDL { get; init; }
    public long TotalMs { get; init; }
    public List<(string MaDK, string MaHV, bool Ok, string Message, double Ms)> ChiTiet { get; init; } = new();
}

public sealed class TimedQuery<T>
{
    public DbTarget Target { get; init; }
    public List<T> Rows { get; init; } = new();
    public double Ms { get; init; }
}

/// <summary>
/// Các kịch bản so sánh Base và Opt. Mỗi lệnh gọi dùng kết nối riêng để chạy song song
/// và đo thời gian phản hồi từ phía ứng dụng.
/// </summary>
public sealed class DemoService(ProcRunner db, ILogger<DemoService> logger)
{
    /// <summary>Thời điểm giả lập giờ cao điểm hôm nay (18:00) để demo chạy được cả ngoài giờ mở cửa.</summary>
    public static DateTime GioCaoDiem => DateTime.Today.AddHours(18);

    private async Task<(double Ms, string? Error, T? Result)> CallAsync<T>(DbTarget target, string proc, object param)
    {
        var sw = Stopwatch.StartNew();
        try
        {
            await using var conn = db.CreateConnection(target);
            try { await conn.OpenAsync(); }
            catch (SqlException ex) { throw new DatabaseUnavailableException(target, SqlErrorClassifier.OpenFailureMessage(ex.Number), ex); }
            var r = await conn.QueryFirstOrDefaultAsync<T>(new CommandDefinition(proc, param,
                commandType: CommandType.StoredProcedure, commandTimeout: db.CommandTimeoutSeconds));
            return (sw.Elapsed.TotalMilliseconds, null, r);
        }
        catch (SqlException ex)
        {
            var kind = SqlErrorClassifier.Classify(ex.Number);
            if (kind == SqlErrorKind.Connection) throw new DatabaseUnavailableException(target, SqlErrorClassifier.FriendlyMessage(ex.Number), ex);
            return (sw.Elapsed.TotalMilliseconds, kind == SqlErrorKind.Business ? ex.Message : $"{SqlErrorClassifier.FriendlyMessage(ex.Number)} ({ex.Number})", default);
        }
    }

    private static async Task<List<TOut>> ParallelAsync<TIn, TOut>(IEnumerable<TIn> items, int degree, Func<TIn, Task<TOut>> body)
    {
        var bag = new ConcurrentBag<(int I, TOut R)>();
        await Parallel.ForEachAsync(items.Select((x, i) => (x, i)), new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, degree) },
            async (p, _) => bag.Add((p.i, await body(p.x))));
        return bag.OrderBy(x => x.I).Select(x => x.R).ToList();
    }

    /// <summary>Mở sẵn các kết nối trong pool để lần đo đầu không tính thời gian thiết lập kết nối.</summary>
    private Task WarmUpAsync(DbTarget target, int songSong) =>
        ParallelAsync(Enumerable.Range(0, songSong), songSong, _ => CallAsync<ChiNhanh>(target, "dbo.sp_DanhMuc_ChiNhanh", new { }));

    /// <summary>KB3: xác thực + ghi check-in cho N hội viên với mức song song cho trước, sau đó check-out để trả lại trạng thái.</summary>
    public async Task<BenchmarkResult> CheckInAsync(DbTarget target, int soLuot, int songSong)
    {
        var mau = await db.QueryAsync<HoiVienMau>("dbo.sp_Demo_HoiVienMau", new { Top = soLuot }, target);
        var vao = GioCaoDiem;
        await WarmUpAsync(target, songSong);
        var sw = Stopwatch.StartNew();
        var calls = await ParallelAsync(mau, songSong, async m =>
        {
            var r = await CallAsync<CheckInResult>(target, "dbo.sp_CheckIn", new { m.MaHV, MaTB = m.MaTBGoiY, ThoiDiem = vao });
            return (r.Ms, r.Error);
        });
        sw.Stop();
        // Dọn dẹp: check-out tất cả (không tính thời gian)
        await ParallelAsync(mau, songSong, m => CallAsync<CheckOutResult>(target, "dbo.sp_CheckOut", new { m.MaHV, ThoiDiem = vao.AddHours(1) }));
        return BenchmarkResult.From(target, "Check-in (sp_CheckIn)", calls, sw.ElapsedMilliseconds,
            $"{mau.Count} hội viên, {songSong} luồng song song, giả lập lúc {vao:HH:mm}");
    }

    /// <summary>KB5: N yêu cầu đặt cùng một HLV, cùng khung giờ, gửi đồng thời.</summary>
    public async Task<OverbookingResult> OverbookingAsync(DbTarget target, int soYeuCau, int delayMs)
    {
        var (slot, goi) = await db.QueryMultipleAsync("dbo.sp_Demo_ChuanBiDatLich", new { SoYeuCau = soYeuCau },
            async g => (await g.ReadFirstAsync<DemoSlot>(), (await g.ReadAsync<DemoGoi>()).AsList()), target);

        var sw = Stopwatch.StartNew();
        var res = await ParallelAsync(goi, goi.Count, async x =>
        {
            var r = await CallAsync<DatLichResult>(target, "dbo.sp_DatLichPT",
                new { x.MaDK, slot.MaNV, slot.MaCN, TGBatDau = slot.TGBatDau, SoPhut = 60, DelayMs = delayMs });
            return (x.MaDK, x.MaHV, Ok: r.Error is null, Message: r.Error ?? $"Đặt thành công, mã lịch {r.Result?.MaLH}", r.Ms);
        });
        sw.Stop();

        var lich = await db.QueryAsync<LichHlvItem>("dbo.sp_LichPT_LichHLV", new { slot.MaNV, Ngay = slot.TGBatDau.Date }, target);
        var soLich = lich.Count(l => l.TGBatDau == slot.TGBatDau);
        try
        {
            await db.ExecuteAsync("dbo.sp_Demo_DonDepDatLich", new { slot.MaNV, TGBatDau = slot.TGBatDau }, target);
        }
        catch (BusinessRuleException ex)
        {
            logger.LogWarning(ex, "Không dọn được lịch demo");
        }

        return new OverbookingResult
        {
            Target = target, Slot = slot, SoYeuCau = goi.Count, SoThanhCong = res.Count(r => r.Ok),
            SoLichTrongCSDL = soLich, TotalMs = sw.ElapsedMilliseconds, ChiTiet = res
        };
    }

    /// <summary>KB2: lập + thanh toán N hóa đơn nhỏ; chỉ đo bước thanh toán (gồm cập nhật điểm/hạng).</summary>
    public async Task<BenchmarkResult> ThanhToanAsync(DbTarget target, int soHoaDon)
    {
        var maCN = (await db.QueryAsync<ChiNhanh>("dbo.sp_DanhMuc_ChiNhanh", null, target)).First().MaCN;
        var nv = (await db.QueryAsync<NhanVienItem>("dbo.sp_DanhMuc_NhanVienLapHD", new { MaCN = maCN }, target)).FirstOrDefault()
                 ?? throw new BusinessRuleException(50000, $"Chi nhánh {maCN} không có nhân viên lập hóa đơn.");
        var sp = (await db.QueryAsync<SanPhamItem>("dbo.sp_DanhMuc_SanPham", new { MaCN = maCN }, target))
                 .OrderByDescending(s => s.SoLuongTon).First();
        var mau = await db.QueryAsync<HoiVienMau>("dbo.sp_Demo_HoiVienMau", new { Top = soHoaDon }, target);

        var calls = new List<(double, string?)>();
        var total = Stopwatch.StartNew();
        foreach (var m in mau)
        {
            var tvp = new DataTable();
            tvp.Columns.Add("MaGoi", typeof(string)); tvp.Columns.Add("MaSP", typeof(string)); tvp.Columns.Add("SoLuong", typeof(int));
            tvp.Rows.Add(DBNull.Value, sp.MaSP, 1);
            var hd = await CallAsync<HoaDonTaoResult>(target, "dbo.sp_HoaDon_Tao",
                new { nv.MaNV, m.MaHV, GiamGia = 0m, ChiTiet = tvp.AsTableValuedParameter("dbo.tt_ChiTietHoaDon") });
            if (hd.Error is not null) { calls.Add((0, hd.Error)); continue; }
            var tt = await CallAsync<ThanhToanResult>(target, "dbo.sp_ThanhToanHoaDon", new { hd.Result!.MaHD, HinhThuc = "Tiền mặt", MaGiaoDich = (string?)null });
            calls.Add((tt.Ms, tt.Error));
        }
        total.Stop();
        return BenchmarkResult.From(target, "Thanh toán + cập nhật điểm/hạng (sp_ThanhToanHoaDon)", calls, total.ElapsedMilliseconds,
            $"{mau.Count} hóa đơn 1 sản phẩm ({sp.TenSP}) tại {maCN}, chạy tuần tự");
    }

    /// <summary>Chạy một báo cáo nhiều lần, lấy thời gian trung vị.</summary>
    public async Task<TimedQuery<T>> TimeQueryAsync<T>(DbTarget target, string proc, object param, int lan = 3)
    {
        var times = new List<double>();
        List<T> rows = new();
        for (var i = 0; i < lan; i++)
        {
            var sw = Stopwatch.StartNew();
            rows = await db.QueryAsync<T>(proc, param, target);
            times.Add(sw.Elapsed.TotalMilliseconds);
        }
        times.Sort();
        return new TimedQuery<T> { Target = target, Rows = rows, Ms = times[times.Count / 2] };
    }
}
