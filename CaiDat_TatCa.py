"""Cài đặt toàn bộ CSDL FitLife Hub bằng MỘT lệnh (Windows / Linux / macOS), theo bố cục repo của nhóm.

Đặt file này ở thư mục gốc repo (cùng cấp với database_original/, database_optimized/, scripts_database/, app/).

Thứ tự thực hiện:
  1. FitLifeHub_Original và FitLifeHub: 0_CreateDatabase -> 1_CreateTables -> 2_AddConstraints (cả hai thư mục database_*)
  2. Sinh dữ liệu MỘT lần (GenerateSampleData_v2.py) và nạp CÙNG dữ liệu vào cả hai CSDL
  3. UPDATE STATISTICS ... WITH FULLSCAN trên cả hai CSDL, rồi chạy benchmark/KiemTraDuLieu.sql (kiểm tra dữ liệu)
  4. Thiết kế vật lý, CHỈ trên FitLifeHub:
        scripts_database/index/1_CheckAndDrop.sql -> 2_CreateIndex.sql            (giai đoạn "Index")
        scripts_database/partition/1_CreatePartition.sql  (chỉ khi có --partition)  (giai đoạn "IndexPartition")
  5. Procedure của app: 01 (cả hai) -> 02 (cả hai) -> 03 (CHỈ FitLifeHub) -> 04 dữ liệu demo (cả hai)
  6. Ghi chuỗi kết nối vào app/src/FitLifeHub.Web/appsettings.Development.json
FitLifeHub_Original luôn giữ nguyên thiết kế gốc (không chỉ mục bổ sung, không partition).
Không cần sqlcmd: script SQL chạy qua pyodbc (tách theo dòng GO, QUOTED_IDENTIFIER mặc định ON nên
tạo/rebuild chỉ mục có lọc không bị lỗi 1934).

Ví dụ:
  python CaiDat_TatCa.py --dry-run                               # chỉ kiểm tra đường dẫn file, KHÔNG kết nối CSDL
  python CaiDat_TatCa.py                                         # Windows Authentication, giai đoạn Index
  python CaiDat_TatCa.py --server "localhost\\SQLEXPRESS"
  python CaiDat_TatCa.py --server localhost --user sa --password "MatKhau"
  python CaiDat_TatCa.py --tao-lai                               # XÓA hai CSDL cũ rồi tạo lại từ đầu
  python CaiDat_TatCa.py --tao-lai --partition                   # Index + Partition (giai đoạn IndexPartition)
  python CaiDat_TatCa.py --chi-app                               # chỉ cài lại procedure của app (01-04)
  python CaiDat_TatCa.py --chi-thiet-ke                          # chỉ chạy lại thiết kế vật lý trên CSDL đã có dữ liệu

Lưu ý đo hiệu năng: không chạy lại 3_Benchmark.sql cùng một CSDL/giai đoạn nếu muốn giữ kết quả cũ (mỗi lần chạy xóa
kết quả cũ của giai đoạn đó). Cài lại bằng --tao-lai sẽ xóa luôn bảng BenchmarkResult.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ORIG, OPT = "FitLifeHub_Original", "FitLifeHub"
GO_RE = re.compile(r"^\s*GO\s*(?:--.*)?$", re.IGNORECASE | re.MULTILINE)
SKIP_DIRS = {"node_modules", ".git", "bin", "obj", "__pycache__"}


def say(msg: str) -> None:
    print(msg, flush=True)


# ---------------------------------------------------------------- tìm file theo bố cục repo
def find(*candidates: str) -> Path | None:
    """Thử lần lượt các đường dẫn (tính từ thư mục gốc); nếu không có thì tìm theo tên file trong repo."""
    for c in candidates:
        if (ROOT / c).is_file():
            return ROOT / c
    for name in dict.fromkeys(Path(c).name for c in candidates):
        hits = sorted(p for p in ROOT.rglob(name) if not SKIP_DIRS & set(p.parts))
        if len(hits) == 1:
            return hits[0]
    return None


def db_script(folder: str, name: str) -> Path | None:
    p = ROOT / folder / name          # trùng tên giữa hai thư mục nên KHÔNG tìm theo tên
    return p if p.is_file() else None


def resolve_files(args) -> tuple[dict, list[str]]:
    files: dict[str, object] = {}
    missing: list[str] = []

    def need(key: str, path: Path | None, label: str) -> None:
        if path is None:
            missing.append(label)
        files[key] = path

    if not args.chi_app and not args.chi_thiet_ke:
        for folder, tag in (("database_original", "orig"), ("database_optimized", "opt")):
            for n in ("0_CreateDatabase.sql", "1_CreateTables.sql", "2_AddConstraints.sql"):
                need(f"{tag}:{n}", db_script(folder, n), f"{folder}/{n}")
        need("gen", find("scripts_database/sample_data/GenerateSampleData.py",
                         "scripts_database/GenerateSampleData.py", "GenerateSampleData.py"),
             "GenerateSampleData.py")
        files["kiemtra"] = find("benchmark/KiemTraDuLieu.sql")      # tùy chọn
    if not args.chi_app and not args.khong_index:
        need("idx_drop", find("scripts_database/index/1_CheckAndDrop.sql", "scripts_database/index/1_Check_And_Drop.sql"),
             "scripts_database/index/1_CheckAndDrop.sql")
        need("idx_create", find("scripts_database/index/2_CreateIndex.sql", "scripts_database/index/2_Create_Indexes.sql"),
             "scripts_database/index/2_CreateIndex.sql")
    if not args.chi_app and args.partition:
        need("partition", find("scripts_database/partition/1_CreatePartition.sql"),
             "scripts_database/partition/1_CreatePartition.sql")
    if not args.chi_thiet_ke:
        for n in ("01_app_chung", "02_app_original", "03_app_optimized", "04_du_lieu_demo"):
            need(n, find(f"app/db-nhom/{n}.sql"), f"app/db-nhom/{n}.sql")
    return files, missing


# ---------------------------------------------------------------- kết nối và chạy SQL
def need_pyodbc():
    try:
        import pyodbc  # noqa: F401
    except ImportError:
        say(">> Chưa có pyodbc, đang cài: python -m pip install pyodbc")
        subprocess.check_call([sys.executable, "-m", "pip", "install", "pyodbc"])
    import pyodbc
    return pyodbc


def pick_driver(pyodbc, wanted: str | None) -> str:
    if wanted:
        return wanted
    drivers = pyodbc.drivers()
    for name in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server"):
        if name in drivers:
            return name
    raise SystemExit("Không tìm thấy 'ODBC Driver 18 for SQL Server' (hoặc 17). Cài tại "
                     "https://learn.microsoft.com/sql/connect/odbc/download-odbc-driver-for-sql-server rồi chạy lại.\n"
                     f"Driver đang có: {drivers}")


def odbc_cs(args, driver: str, db: str) -> str:
    cs = f"Driver={{{driver}}};Server={args.server};Database={db};TrustServerCertificate=yes;"
    return cs + (f"UID={args.user};PWD={args.password};" if args.user else "Trusted_Connection=yes;")


def ado_cs(args, db: str) -> str:
    cs = f"Server={args.server};Database={db};"
    cs += f"User Id={args.user};Password={args.password};" if args.user else "Trusted_Connection=True;"
    return cs + "TrustServerCertificate=True;Connect Timeout=5"


def rel(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def print_rows(cur) -> list[tuple]:
    cols = [d[0] for d in cur.description]
    rows = [tuple("" if v is None else str(v) for v in r) for r in cur.fetchall()]
    width = [min(90, max(len(c), *(len(r[i]) for r in rows))) if rows else len(c) for i, c in enumerate(cols)]
    say("       " + " | ".join(c.ljust(width[i]) for i, c in enumerate(cols)))
    for r in rows:
        say("       " + " | ".join(r[i][:90].ljust(width[i]) for i in range(len(cols))))
    return rows


def run_sql_file(pyodbc, cs_master: str, db: str, path: Path, show: bool = False) -> int:
    """Chạy file .sql (tách theo GO) trên CSDL db. show=True in cả các bảng kết quả.
    Trả về tổng cột 'SoViPham' (nếu có) để báo cáo kiểm tra dữ liệu."""
    say(f"   - {rel(path)}  ({db})")
    sql = path.read_text(encoding="utf-8-sig")
    conn = pyodbc.connect(cs_master, autocommit=True)
    cur = conn.cursor()
    cur.execute(f"USE [{db}]")
    pos, violations = 0, 0
    t0 = time.perf_counter()
    for m in list(GO_RE.finditer(sql)) + [None]:
        end = m.start() if m else len(sql)
        batch = sql[pos:end]
        line = sql.count("\n", 0, pos) + 1
        pos = m.end() if m else len(sql)
        if not batch.strip():
            continue
        try:
            cur.execute(batch)
            while True:
                for _, text in (cur.messages or []):
                    msg = re.sub(r"^\[[^\]]*\](\[[^\]]*\])*", "", text).strip()
                    if msg and not msg.startswith("Changed database context"):
                        say(f"       {msg}")
                if cur.description and show:
                    rows = print_rows(cur)
                    if cur.description[-1][0] == "SoViPham" or (len(cur.description) > 1 and cur.description[1][0] == "SoViPham"):
                        violations += sum(int(r[1]) for r in rows if r[1].lstrip("-").isdigit())
                if not cur.nextset():
                    break
        except pyodbc.Error as e:
            conn.close()
            detail = re.sub(r"\[[^\]]*\]", "", str(e.args[1] if len(e.args) > 1 else e)).strip()
            raise SystemExit(f"\nLỖI khi chạy {rel(path)} trên {db}, khối lệnh bắt đầu ở dòng {line}:\n   {detail}")
    conn.close()
    say(f"       xong ({time.perf_counter() - t0:.1f}s)")
    return violations


def scalar(pyodbc, cs_master: str, sql: str, *params):
    conn = pyodbc.connect(cs_master, autocommit=True)
    try:
        return conn.cursor().execute(sql, *params).fetchval()
    finally:
        conn.close()


def db_has_data(pyodbc, cs_master: str, db: str) -> int:
    if scalar(pyodbc, cs_master, "SELECT DB_ID(?)", db) is None:
        return -1
    return scalar(pyodbc, cs_master,
                  f"IF OBJECT_ID(N'[{db}].dbo.HOIVIEN') IS NULL SELECT 0 ELSE SELECT COUNT(*) FROM [{db}].dbo.HOIVIEN")


def drop_db(pyodbc, cs_master: str, db: str) -> None:
    conn = pyodbc.connect(cs_master, autocommit=True)
    conn.execute(f"IF DB_ID(N'{db}') IS NOT NULL BEGIN ALTER DATABASE [{db}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [{db}]; END")
    conn.close()
    say(f"   - đã xóa CSDL {db}")


def update_stats(pyodbc, cs_master: str, db: str) -> None:
    t0 = time.perf_counter()
    conn = pyodbc.connect(cs_master, autocommit=True)
    conn.execute(f"USE [{db}]")
    conn.execute("DECLARE @s NVARCHAR(MAX) = N''; "
                 "SELECT @s += N'UPDATE STATISTICS ' + QUOTENAME(SCHEMA_NAME(schema_id)) + N'.' + QUOTENAME(name) + N' WITH FULLSCAN;' "
                 "FROM sys.tables; EXEC (@s);")
    conn.close()
    say(f"   - UPDATE STATISTICS WITH FULLSCAN {db} ({time.perf_counter() - t0:.0f}s)")


def load_generator(path: Path):
    spec = importlib.util.spec_from_file_location("fitlife_generator", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def write_appsettings(args) -> None:
    path = ROOT / "app" / "src" / "FitLifeHub.Web" / "appsettings.Development.json"
    if not path.parent.exists():
        say("   - không thấy app/src/FitLifeHub.Web, bỏ qua bước ghi chuỗi kết nối")
        return
    data = {}
    if path.exists():
        try:
            data = json.loads(path.read_text(encoding="utf-8-sig"))
        except ValueError:
            data = {}
    data["ConnectionStrings"] = {"FitLifeHub": ado_cs(args, OPT), "FitLifeHub_Original": ado_cs(args, ORIG)}
    data.setdefault("Logging", {"LogLevel": {"Default": "Information", "Microsoft.AspNetCore": "Warning"}})
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    say(f"   - đã ghi chuỗi kết nối vào {rel(path)}")


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Cài đặt CSDL FitLife Hub (2 CSDL + dữ liệu mẫu + thiết kế vật lý + procedure của app)",
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--server", default="localhost", help=r"Tên server, ví dụ localhost hoặc localhost\SQLEXPRESS")
    p.add_argument("--user", help="Tài khoản SQL (bỏ trống = Windows Authentication)")
    p.add_argument("--password", default="")
    p.add_argument("--driver", help="Tên ODBC driver (mặc định tự chọn 18, rồi 17)")
    p.add_argument("--tao-lai", action="store_true", help="XÓA FitLifeHub và FitLifeHub_Original nếu đã có, rồi tạo lại")
    p.add_argument("--so-hoi-vien", type=int, default=70000, help="Số hội viên sinh ra (mặc định 70000)")
    p.add_argument("--hoa-don-moi-hoi-vien", type=int, default=5, help="Số hóa đơn mỗi hội viên (mặc định 5)")
    p.add_argument("--seed", type=int, default=20261206, help="Seed sinh dữ liệu (mặc định 20261206)")
    p.add_argument("--khong-index", action="store_true", help="Không tạo chỉ mục trên FitLifeHub")
    p.add_argument("--partition", action="store_true", help="Sau chỉ mục, partition CHECKIN trên FitLifeHub (giai đoạn IndexPartition)")
    p.add_argument("--chi-app", action="store_true", help="Chỉ chạy lại procedure của app (01-04) trên CSDL đã có")
    p.add_argument("--chi-thiet-ke", action="store_true", help="Chỉ chạy lại thiết kế vật lý (chỉ mục, partition) trên FitLifeHub đã có dữ liệu")
    p.add_argument("--bo-qua-demo", action="store_true", help="Không chạy 04_du_lieu_demo.sql")
    p.add_argument("--bo-qua-kiem-tra", action="store_true", help="Không chạy benchmark/KiemTraDuLieu.sql sau khi nạp")
    p.add_argument("--giu-csv", type=Path, help="Thư mục lưu file CSV sinh ra (mặc định: dùng thư mục tạm rồi xóa)")
    p.add_argument("--dry-run", action="store_true", help="Chỉ kiểm tra đường dẫn file và in kế hoạch, KHÔNG kết nối CSDL")
    args = p.parse_args()
    if args.chi_app and args.chi_thiet_ke:
        p.error("--chi-app và --chi-thiet-ke không dùng cùng nhau")
    if args.khong_index and args.partition and not args.chi_thiet_ke:
        say(">> Cảnh báo: --partition không kèm chỉ mục sẽ cho giai đoạn 'Partition' thuần, không phải IndexPartition.")
    return args


def print_plan(args, files: dict) -> None:
    say("== Kế hoạch")
    if not args.chi_app and not args.chi_thiet_ke:
        say("   1. Tạo FitLifeHub_Original và FitLifeHub (0, 1, 2 của database_original / database_optimized)")
        say(f"   2. Sinh {args.so_hoi_vien:,} hội viên x {args.hoa_don_moi_hoi_vien} hóa đơn (seed {args.seed}) bằng {rel(files['gen']) if files.get('gen') else '?'}, nạp vào cả hai")
        say("   3. UPDATE STATISTICS WITH FULLSCAN" + ("" if args.bo_qua_kiem_tra else " + benchmark/KiemTraDuLieu.sql"))
    if not args.chi_app:
        if not args.khong_index:
            say("   4. FitLifeHub: 1_CheckAndDrop -> 2_CreateIndex")
        if args.partition:
            say("   4b. FitLifeHub: 1_CreatePartition (CHECKIN theo tháng)")
    if not args.chi_thiet_ke:
        say("   5. App: 01 (cả hai) -> 02 (cả hai) -> 03 (chỉ FitLifeHub)" + ("" if args.bo_qua_demo else " -> 04 (cả hai)"))
        say("   6. Ghi chuỗi kết nối vào appsettings.Development.json")


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = parse_args()
    files, missing = resolve_files(args)
    print_plan(args, files)
    say("\n== File sẽ dùng")
    for k, v in files.items():
        say(f"   {k:<22} {rel(v) if v else ('(không có, bỏ qua)' if k == 'kiemtra' else 'THIẾU')}")
    if missing:
        raise SystemExit("\nThiếu file (kiểm tra bố cục repo, chạy từ thư mục gốc repo):\n   - " + "\n   - ".join(missing))
    if args.dry_run:
        say("\nDry-run xong: đủ file, chưa kết nối CSDL.")
        return 0

    pyodbc = need_pyodbc()
    driver = pick_driver(pyodbc, args.driver)
    cs_master = odbc_cs(args, driver, "master")
    say(f"\n== Kết nối {args.server} bằng {driver} ({'SQL login ' + args.user if args.user else 'Windows Authentication'})")
    try:
        ver = scalar(pyodbc, cs_master, "SELECT CAST(SERVERPROPERTY('ProductVersion') AS NVARCHAR(50)) + N' ' + CAST(SERVERPROPERTY('Edition') AS NVARCHAR(100))")
    except pyodbc.Error as e:
        raise SystemExit(f"Không kết nối được SQL Server '{args.server}':\n   {e}\n"
                         "Kiểm tra: dịch vụ SQL Server đang chạy, tên server/instance đúng (Express: localhost\\SQLEXPRESS), "
                         "tài khoản/mật khẩu nếu dùng SQL login.")
    say(f"   SQL Server {ver}")
    t_all = time.perf_counter()

    if not args.chi_app and not args.chi_thiet_ke:
        say("\n== Bước 1: tạo hai CSDL và bảng")
        for db in (ORIG, OPT):
            n = db_has_data(pyodbc, cs_master, db)
            if n >= 0 and args.tao_lai:
                drop_db(pyodbc, cs_master, db)
            elif n > 0:
                raise SystemExit(f"CSDL {db} đã có {n:,} hội viên. Chạy lại với --tao-lai để XÓA và tạo lại từ đầu, "
                                 "--chi-app để chỉ cài lại procedure, hoặc --chi-thiet-ke để chỉ chạy lại chỉ mục/partition.")
            elif n == 0:
                drop_db(pyodbc, cs_master, db)   # CSDL rỗng/dở dang từ lần chạy trước
        for tag in ("orig", "opt"):
            for n in ("0_CreateDatabase.sql", "1_CreateTables.sql", "2_AddConstraints.sql"):
                run_sql_file(pyodbc, cs_master, "master", files[f"{tag}:{n}"])

        say(f"\n== Bước 2: sinh {args.so_hoi_vien:,} hội viên (một lần) và nạp cùng dữ liệu vào cả hai CSDL (vài phút)")
        gen = load_generator(files["gen"])
        out = args.giu_csv or Path(tempfile.mkdtemp(prefix="fitlife_csv_"))
        try:
            counts = gen.generate_data(out, args.so_hoi_vien, args.hoa_don_moi_hoi_vien, args.seed, "GEN", 0)
            say("   " + ", ".join(f"{t} {c:,}" for t, c in counts.items() if t in ("HOIVIEN", "HOADON", "CHECKIN", "LICHHEN_PT", "NHATKY_TONKHO")))
            for db in (ORIG, OPT):
                say(f"   - nạp {db}")
                try:
                    gen.load_csvs(out, odbc_cs(args, driver, db), 1000)
                except Exception as e:      # noqa: BLE001
                    raise SystemExit(f"Nạp dữ liệu vào {db} bị lỗi:\n   {e}\n"
                                     "Nếu là lỗi CHECK constraint (ví dụ trạng thái 'Đã hủy' của GOI_DANGKY), sửa 2_AddConstraints.sql "
                                     "ở cả hai thư mục database_* rồi chạy lại với --tao-lai.")
        finally:
            if not args.giu_csv:
                shutil.rmtree(out, ignore_errors=True)

        say("\n== Bước 3: cập nhật thống kê và kiểm tra dữ liệu")
        for db in (ORIG, OPT):
            update_stats(pyodbc, cs_master, db)
        if files.get("kiemtra") and not args.bo_qua_kiem_tra:
            v = run_sql_file(pyodbc, cs_master, OPT, files["kiemtra"], show=True)
            say("   => " + ("Không có vi phạm." if v == 0 else f"CÓ {v:,} vi phạm, xem bảng phía trên trước khi đo hiệu năng."))

    if not args.chi_app and not (args.khong_index and not args.partition):
        say("\n== Bước 4: thiết kế vật lý cho FitLifeHub")
        if not args.khong_index:
            run_sql_file(pyodbc, cs_master, OPT, files["idx_drop"])
            run_sql_file(pyodbc, cs_master, OPT, files["idx_create"])
        if args.partition:
            run_sql_file(pyodbc, cs_master, OPT, files["partition"], show=True)

    if not args.chi_thiet_ke:
        say("\n== Bước 5: procedure của ứng dụng")
        for db in (ORIG, OPT):
            run_sql_file(pyodbc, cs_master, db, files["01_app_chung"])
        for db in (ORIG, OPT):
            run_sql_file(pyodbc, cs_master, db, files["02_app_original"])
        run_sql_file(pyodbc, cs_master, OPT, files["03_app_optimized"])      # chỉ FitLifeHub
        if not args.bo_qua_demo:
            for db in (ORIG, OPT):
                run_sql_file(pyodbc, cs_master, db, files["04_du_lieu_demo"])
        say("\n== Bước 6: cấu hình ứng dụng")
        write_appsettings(args)

    conn = pyodbc.connect(cs_master, autocommit=True)
    say("\n== Tóm tắt")
    for db in (ORIG, OPT):
        row = conn.execute(f"SELECT (SELECT COUNT(*) FROM [{db}].dbo.HOIVIEN), (SELECT COUNT(*) FROM [{db}].dbo.HOADON), "
                           f"(SELECT COUNT(*) FROM [{db}].dbo.CHECKIN), (SELECT COUNT(*) FROM [{db}].dbo.LICHHEN_PT)").fetchone()
        say(f"   {db:<20} hội viên {row[0]:>8,} | hóa đơn {row[1]:>8,} | check-in {row[2]:>9,} | lịch PT {row[3]:>8,}")
        n_idx = conn.execute(f"SELECT COUNT(*) FROM [{db}].sys.indexes i JOIN [{db}].sys.tables t ON t.object_id = i.object_id "
                             "WHERE i.type > 0 AND i.is_primary_key = 0 AND i.is_unique_constraint = 0").fetchval()
        n_part = conn.execute(f"SELECT COUNT(*) FROM [{db}].sys.partitions WHERE object_id = OBJECT_ID(N'[{db}].dbo.CHECKIN') AND index_id IN (0, 1)").fetchval()
        say(f"   {'':<20} chỉ mục ngoài PK/UNIQUE constraint: {n_idx} | số phân vùng của CHECKIN: {n_part}")
    conn.close()
    say(f"\nHOÀN TẤT sau {(time.perf_counter() - t_all) / 60:.1f} phút.")
    if not args.chi_thiet_ke:
        say("Chạy ứng dụng:\n   cd app\\src\\FitLifeHub.Web\n   dotnet run --urls http://localhost:5080\nrồi mở http://localhost:5080")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())