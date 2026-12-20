"""Đo hiệu năng TRƯỚC (FitLifeHub_Original) và SAU (FitLifeHub) tối ưu cho 5 vấn đề của đề.

Chạy sau khi đã cài đặt xong (CaiDat_TatCa.ps1). Các thao tác ghi (check-in, đặt lịch, thanh toán) được
chạy trong giao dịch rồi ROLLBACK, riêng phép thử đặt lịch đồng thời có dọn dẹp lại, nên dữ liệu không đổi.

    python DoHieuNang.py                                   # Windows Authentication, server localhost
    python DoHieuNang.py --server localhost\\SQLEXPRESS
    python DoHieuNang.py --server localhost --user sa --password "MatKhau"

Kết quả in ra dạng bảng và lưu vào ket_qua_do.md (dán thẳng vào báo cáo).
Cần: pip install pyodbc, ODBC Driver 17/18 for SQL Server.
"""

from __future__ import annotations

import argparse
import statistics
import sys
import threading
import time
from datetime import date, datetime, timedelta
from pathlib import Path

DBS = (("Trước (FitLifeHub_Original)", "FitLifeHub_Original"), ("Sau (FitLifeHub)", "FitLifeHub"))


def connect(args, db: str, autocommit: bool = False):
    import pyodbc
    pyodbc.pooling = False   # mỗi luồng một kết nối thật, không dùng lại kết nối còn giao dịch dở
    drivers = [d for d in pyodbc.drivers() if "SQL Server" in d and ("18" in d or "17" in d)]
    driver = args.driver or (sorted(drivers)[-1] if drivers else "ODBC Driver 18 for SQL Server")
    cs = f"Driver={{{driver}}};Server={args.server};Database={db};TrustServerCertificate=yes;"
    cs += f"UID={args.user};PWD={args.password};" if args.user else "Trusted_Connection=yes;"
    return pyodbc.connect(cs, autocommit=autocommit)


def session_reads(cur) -> int:
    return cur.execute("SELECT logical_reads FROM sys.dm_exec_sessions WHERE session_id = @@SPID").fetchval()


def drain(cur) -> list:
    """Đọc hết các result set; trả về dòng đầu của result set đầu tiên (nếu có)."""
    first = None
    while True:
        try:
            if cur.description is not None:
                rows = cur.fetchall()
                if first is None and rows:
                    first = rows[0]
        except Exception:
            pass
        if not cur.nextset():
            break
    return first


def run_case(conn, sql: str, params_list: list[tuple], rollback: bool) -> dict:
    cur = conn.cursor()
    times, reads, errors = [], [], 0
    # chạy nóng 1 lần (nạp plan + cache) rồi mới đo
    for i, params in enumerate([params_list[0]] + params_list):
        r0 = session_reads(cur)
        t0 = time.perf_counter()
        try:
            cur.execute(sql, params)
            drain(cur)
        except Exception:
            errors += 1
        dt = (time.perf_counter() - t0) * 1000
        if rollback:
            conn.rollback()
        else:
            conn.commit()
        r1 = session_reads(cur)
        if i > 0:
            times.append(dt)
            reads.append(r1 - r0)
    times.sort()
    return {"n": len(times), "avg": statistics.mean(times), "p95": times[int(len(times) * 0.95) - 1] if len(times) > 1 else times[0],
            "reads": int(statistics.mean(reads)), "errors": errors}


def concurrent_checkin(args, db: str, samples: list[tuple], threads: int, per_thread: int, at: datetime) -> dict:
    lat: list[float] = []
    lock = threading.Lock()
    errors = [0]

    def worker(k: int):
        conn = connect(args, db)
        cur = conn.cursor()
        for j in range(per_thread):
            mahv, matb = samples[(k * per_thread + j) % len(samples)]
            t0 = time.perf_counter()
            try:
                cur.execute("EXEC dbo.sp_CheckIn @MaHV = ?, @MaTB = ?, @ThoiDiem = ?", (mahv, matb, at))
                drain(cur)
            except Exception:
                with lock:
                    errors[0] += 1
            dt = (time.perf_counter() - t0) * 1000
            conn.rollback()
            with lock:
                lat.append(dt)
        conn.close()

    ts = [threading.Thread(target=worker, args=(k,)) for k in range(threads)]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    lat.sort()
    return {"n": len(lat), "avg": statistics.mean(lat), "p95": lat[int(len(lat) * 0.95) - 1], "errors": errors[0]}


def concurrent_booking(args, db: str, n: int) -> dict:
    conn = connect(args, db, autocommit=True)
    cur = conn.cursor()
    cur.execute("EXEC dbo.sp_Demo_ChuanBiDatLich @SoYeuCau = ?", n)
    slot = cur.fetchone()
    cur.nextset()
    goi = cur.fetchall()
    manv, macn, tg = slot.MaNV, slot.MaCN, slot.TGBatDau
    ok = [0]
    fail = [0]
    lock = threading.Lock()
    barrier = threading.Barrier(len(goi))

    def worker(madk: str):
        c = connect(args, db, autocommit=True)
        k = c.cursor()
        barrier.wait()
        try:
            k.execute("EXEC dbo.sp_DatLichPT @MaDK = ?, @MaNV = ?, @MaCN = ?, @TGBatDau = ?, @SoPhut = 60, @DelayMs = 200",
                      (madk, manv, macn, tg))
            drain(k)
            with lock:
                ok[0] += 1
        except Exception:
            with lock:
                fail[0] += 1
        c.close()

    ts = [threading.Thread(target=worker, args=(g.MaDK,)) for g in goi]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    trung = cur.execute("SELECT COUNT(*) FROM dbo.LICHHEN_PT WHERE MaNV = ? AND TGBatDau = ? AND TrangThai = N'Đã đặt'", (manv, tg)).fetchval()
    cur.execute("EXEC dbo.sp_Demo_DonDepDatLich @MaNV = ?, @TGBatDau = ?", (manv, tg))
    drain(cur)
    conn.close()
    return {"yeucau": len(goi), "thanhcong": ok[0], "tuchoi": fail[0], "solich": trung, "hlv": manv, "gio": tg}


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description="Đo hiệu năng trước/sau tối ưu FitLife Hub")
    p.add_argument("--server", default="localhost")
    p.add_argument("--user")
    p.add_argument("--password", default="")
    p.add_argument("--driver", help="Tên ODBC driver, mặc định tự chọn bản 18/17")
    p.add_argument("--lan", type=int, default=30, help="Số lần lặp mỗi phép đo (mặc định 30)")
    p.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "ket_qua_do.md")
    args = p.parse_args()

    today = date.today()
    peak = datetime.combine(today, datetime.min.time()) + timedelta(hours=18, minutes=30)
    prev = (today.replace(day=1) - timedelta(days=1))
    past_day = today - timedelta(days=7)

    # ---- Chọn tham số mẫu (lấy trên FitLifeHub, dữ liệu hai CSDL giống nhau) ----
    conn = connect(args, "FitLifeHub", autocommit=True)
    cur = conn.cursor()
    cur.execute("EXEC dbo.sp_Demo_HoiVienMau @Top = 300")
    ci_samples = [(r.MaHV, r.MaTBGoiY) for r in cur.fetchall() if r.MaTBGoiY]
    heavy = [r[0] for r in cur.execute(
        "SELECT TOP (60) hd.MaHV FROM dbo.HOADON hd WHERE hd.MaHV LIKE '%-HV-%' AND hd.TrangThai = N'Đã thanh toán' "
        "GROUP BY hd.MaHV ORDER BY COUNT(*) DESC, hd.MaHV").fetchall()]
    seller = cur.execute(
        "SELECT TOP (1) nv.MaNV FROM dbo.NHANVIEN nv JOIN dbo.LICHSU_CONGTAC ls ON ls.MaNV = nv.MaNV AND ls.DenNgay IS NULL "
        "WHERE nv.ChucVu = N'Lễ tân' ORDER BY nv.MaNV").fetchval()
    goi = cur.execute("SELECT TOP (1) MaGoi FROM dbo.GOIDICHVU WHERE SoBuoiPT = 0 AND TrangThai IN (N'Đang bán', N'Dang ban') ORDER BY GiaTien DESC").fetchval()
    cn1 = cur.execute("SELECT MIN(MaCN) FROM dbo.CHINHANH").fetchval()
    conn.close()
    if not ci_samples:
        print("Không tìm được hội viên có gói còn hạn để thử check-in. Hãy nạp dữ liệu bằng GenerateSampleData.py bản 2.")
        return 1
    n = args.lan

    pay_sql = """SET NOCOUNT ON;
DECLARE @ct dbo.tt_ChiTietHoaDon; INSERT @ct (MaGoi, MaSP, SoLuong) VALUES (?, NULL, 1);
DECLARE @hd TABLE (MaHD VARCHAR(20), MaCN VARCHAR(20), TamTinh DECIMAL(18,2), GiamGia DECIMAL(18,2), TongTien DECIMAL(18,2));
INSERT @hd EXEC dbo.sp_HoaDon_Tao @MaNV = ?, @MaHV = ?, @GiamGia = 0, @ChiTiet = @ct;
SELECT MaHD FROM @hd;"""

    cases = [
        ("VĐ1", "Check-in: xác thực gói + ghi lượt (sp_CheckIn)", "EXEC dbo.sp_CheckIn @MaHV = ?, @MaTB = ?, @ThoiDiem = ?",
         [(m, t, peak) for m, t in ci_samples[:n * 2]], True),
        ("VĐ1", "Tra cứu lịch sử tập 6 tháng của hội viên (sp_HoiVien_LichSu)", "EXEC dbo.sp_HoiVien_LichSu @MaHV = ?",
         [(m,) for m in heavy[:n]], True),
        ("VĐ3", "Doanh thu 12 tháng theo tháng, mọi chi nhánh (sp_BaoCao_DoanhThu)",
         "EXEC dbo.sp_BaoCao_DoanhThu @TuNgay = ?, @DenNgay = ?, @KieuNhom = 'THANG'",
         [(today - timedelta(days=365), today)] * min(n, 10), True),
        ("VĐ3", "Tỷ lệ lấp đầy theo giờ của 1 chi nhánh, 1 ngày (sp_BaoCao_LapDayTheoGio)",
         "EXEC dbo.sp_BaoCao_LapDayTheoGio @MaCN = ?, @Ngay = ?", [(cn1, past_day - timedelta(days=i % 20)) for i in range(n)], True),
        ("VĐ5", "Hoa hồng HLV tháng trước theo chi nhánh (sp_TinhHoaHong)", "EXEC dbo.sp_TinhHoaHong @Nam = ?, @Thang = ?",
         [(prev.year, prev.month)] * min(n, 10), True),
    ]

    results = []
    for vd, ten, sql, plist, rb in cases:
        row = [vd, ten]
        for _, db in DBS:
            c = connect(args, db)
            r = run_case(c, sql, plist, rb)
            c.close()
            row.append(r)
        results.append(row)
        print(f"{vd} {ten}: trước {row[2]['avg']:.1f} ms / {row[2]['reads']:,} reads  ->  sau {row[3]['avg']:.1f} ms / {row[3]['reads']:,} reads")

    # VĐ4: thanh toán (tạo hóa đơn trước, chỉ đo bước thanh toán), rollback
    row = ["VĐ4", "Thanh toán + tích điểm + xét hạng (sp_ThanhToanHoaDon)"]
    for _, db in DBS:
        c = connect(args, db)
        k = c.cursor()
        times, reads, errs = [], [], 0
        for i, mahv in enumerate(([heavy[0]] + heavy)[: n + 1]):
            k.execute(pay_sql, (goi, seller, mahv))
            mahd = drain(k)[0]
            r0 = session_reads(k)
            t0 = time.perf_counter()
            try:
                k.execute("EXEC dbo.sp_ThanhToanHoaDon @MaHD = ?, @HinhThuc = N'Tiền mặt', @MaGiaoDich = NULL", mahd)
                drain(k)
            except Exception:
                errs += 1
            dt = (time.perf_counter() - t0) * 1000
            r1 = session_reads(k)
            c.rollback()
            if i > 0:
                times.append(dt)
                reads.append(r1 - r0)
        c.close()
        times.sort()
        row.append({"n": len(times), "avg": statistics.mean(times), "p95": times[int(len(times) * 0.95) - 1],
                    "reads": int(statistics.mean(reads)), "errors": errs})
    results.insert(2, row)
    print(f"VĐ4 thanh toán: trước {row[2]['avg']:.1f} ms -> sau {row[3]['avg']:.1f} ms")

    # VĐ1 tải đồng thời: 10 luồng x 20 lượt check-in giờ cao điểm
    conc = []
    for label, db in DBS:
        conc.append(concurrent_checkin(args, db, ci_samples, 10, 20, peak))
    print(f"VĐ1 10 luồng: trước TB {conc[0]['avg']:.1f} ms P95 {conc[0]['p95']:.1f} -> sau TB {conc[1]['avg']:.1f} ms P95 {conc[1]['p95']:.1f}")

    # VĐ2: 20 yêu cầu đặt cùng HLV, cùng giờ, cùng lúc
    book = []
    for label, db in DBS:
        book.append(concurrent_booking(args, db, 20))
    print(f"VĐ2: trước {book[0]['thanhcong']}/{book[0]['yeucau']} thành công -> sau {book[1]['thanhcong']}/{book[1]['yeucau']}")

    # ---- Ghi báo cáo ----
    lines = [f"# Kết quả đo hiệu năng trước/sau tối ưu ({datetime.now():%d/%m/%Y %H:%M}, server {args.server})", "",
             "Mỗi phép đo chạy nóng 1 lần rồi lặp lại; thời gian đo phía client (gồm cả mạng nội bộ), "
             "logical reads lấy từ sys.dm_exec_sessions của chính phiên đo.", "",
             "| Vấn đề | Chức năng | Số lần | Trước: TB ms | Trước: logical reads | Sau: TB ms | Sau: logical reads | Nhanh hơn |",
             "|---|---|---|---|---|---|---|---|"]
    for vd, ten, a, b in results:
        n_txt = f"{a['n']}" + (f" (lỗi {a['errors']}/{b['errors']})" if a['errors'] or b['errors'] else "")
        lines.append(f"| {vd} | {ten} | {n_txt} | {a['avg']:.1f} | {a['reads']:,} | {b['avg']:.1f} | {b['reads']:,} | {a['avg'] / max(b['avg'], 0.01):.0f}x |")
    lines += ["", "## Vấn đề 1: check-in giờ cao điểm, 10 luồng đồng thời x 20 lượt", "",
              "| CSDL | Số lượt | TB ms | P95 ms | Lỗi |", "|---|---|---|---|---|"]
    for (label, _), r in zip(DBS, conc):
        lines.append(f"| {label} | {r['n']} | {r['avg']:.1f} | {r['p95']:.1f} | {r['errors']} |")
    lines += ["", "## Vấn đề 2: 20 yêu cầu đặt cùng một HLV, cùng khung giờ, gửi cùng lúc", "",
              "| CSDL | Yêu cầu | Thành công | Bị từ chối | Số lịch trùng được ghi |", "|---|---|---|---|---|"]
    for (label, _), r in zip(DBS, book):
        lines.append(f"| {label} | {r['yeucau']} | {r['thanhcong']} | {r['tuchoi']} | {r['solich']} |")
    args.output.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\nĐã lưu {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
