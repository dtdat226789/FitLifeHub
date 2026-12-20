"""Cài đặt toàn bộ CSDL FitLife Hub bằng MỘT lệnh (Windows / Linux / macOS).

Thực hiện theo đúng thứ tự:
  1. FitLifeHub_Original : 0_CreateDatabase -> 1_CreateTables -> 2_AddConstraints          (bản CHƯA tối ưu)
  2. FitLifeHub          : 0 -> 1 -> 2 -> database/partition/1_CreatePartition.sql -> 4_Partition (bản TỐI ƯU)
  3. Sinh dữ liệu mẫu (scripts_database/sample_data/GenerateSampleData.py) và nạp CÙNG dữ liệu vào cả hai CSDL
  4. FitLifeHub          : 5_Index -> 6_Function -> 7_BangTongHop_Job -> 8_Trigger
  5. Procedure của app   : 01 (cả hai) -> 02 (Original) -> 03 (FitLifeHub) -> 04 dữ liệu demo (cả hai)
  6. Ghi chuỗi kết nối vào app/src/FitLifeHub.Web/appsettings.Development.json
Không cần sqlcmd: script SQL được chạy qua pyodbc (tách theo dòng GO).

Ví dụ:
  python CaiDat_TatCa.py                                       # SQL Server mặc định, Windows Authentication
  python CaiDat_TatCa.py --server "localhost\\SQLEXPRESS"       # SQL Server Express
  python CaiDat_TatCa.py --server localhost --user sa --password "MatKhau"
  python CaiDat_TatCa.py --tao-lai                             # XÓA hai CSDL cũ rồi tạo lại từ đầu
  python CaiDat_TatCa.py --chi-procedure                       # chỉ cài lại index/function/trigger/procedure
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ORIG, OPT = "FitLifeHub_Original", "FitLifeHub"
GO_RE = re.compile(r"^\s*GO\s*(?:--.*)?$", re.IGNORECASE | re.MULTILINE)


def say(msg: str) -> None:
    print(msg, flush=True)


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


def run_sql_file(pyodbc, cs_master: str, db: str, path: Path) -> None:
    rel = path.relative_to(ROOT)
    say(f"   - {rel}  ({db})")
    sql = path.read_text(encoding="utf-8-sig")
    conn = pyodbc.connect(cs_master, autocommit=True)
    cur = conn.cursor()
    cur.execute(f"USE [{db}]")
    pos = 0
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
                if not cur.nextset():
                    break
        except pyodbc.Error as e:
            conn.close()
            detail = re.sub(r"\[[^\]]*\]", "", str(e.args[1] if len(e.args) > 1 else e)).strip()
            raise SystemExit(f"\nLỖI khi chạy {rel} trên {db}, khối lệnh bắt đầu ở dòng {line}:\n   {detail}")
    conn.close()
    say(f"       xong ({time.perf_counter() - t0:.1f}s)")


def db_has_data(pyodbc, cs_master: str, db: str) -> int:
    conn = pyodbc.connect(cs_master, autocommit=True)
    cur = conn.cursor()
    if cur.execute("SELECT DB_ID(?)", db).fetchval() is None:
        conn.close()
        return -1
    n = cur.execute(f"IF OBJECT_ID(N'[{db}].dbo.HOIVIEN') IS NULL SELECT 0 ELSE SELECT COUNT(*) FROM [{db}].dbo.HOIVIEN").fetchval()
    conn.close()
    return n


def drop_db(pyodbc, cs_master: str, db: str) -> None:
    conn = pyodbc.connect(cs_master, autocommit=True)
    conn.execute(f"IF DB_ID(N'{db}') IS NOT NULL BEGIN ALTER DATABASE [{db}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [{db}]; END")
    conn.close()
    say(f"   - đã xóa CSDL {db}")


def write_appsettings(args) -> None:
    path = ROOT / "app" / "src" / "FitLifeHub.Web" / "appsettings.Development.json"
    if not path.parent.exists():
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
    say(f"   - đã ghi chuỗi kết nối vào {path.relative_to(ROOT)}")


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description="Cài đặt CSDL FitLife Hub (2 CSDL + dữ liệu mẫu + procedure của app)")
    p.add_argument("--server", default="localhost", help=r"Tên server, ví dụ localhost hoặc localhost\SQLEXPRESS")
    p.add_argument("--user", help="Tài khoản SQL (bỏ trống = Windows Authentication)")
    p.add_argument("--password", default="")
    p.add_argument("--driver", help="Tên ODBC driver (mặc định tự chọn 18, rồi 17)")
    p.add_argument("--tao-lai", action="store_true", help="XÓA FitLifeHub và FitLifeHub_Original nếu đã có, rồi tạo lại")
    p.add_argument("--so-hoi-vien", type=int, default=70000, help="Số hội viên sinh ra (mặc định 70000)")
    p.add_argument("--chi-procedure", action="store_true",
                   help="Không tạo bảng/nạp dữ liệu; chỉ chạy lại bước 4-6 (index, function, trigger, procedure)")
    p.add_argument("--bo-qua-demo", action="store_true", help="Không chạy 04_du_lieu_demo.sql")
    args = p.parse_args()

    pyodbc = need_pyodbc()
    driver = pick_driver(pyodbc, args.driver)
    cs_master = odbc_cs(args, driver, "master")
    say(f"== Kết nối {args.server} bằng {driver} ({'SQL login ' + args.user if args.user else 'Windows Authentication'})")
    try:
        conn = pyodbc.connect(cs_master, autocommit=True, timeout=10)
        ver = conn.execute("SELECT CAST(SERVERPROPERTY('ProductVersion') AS NVARCHAR(50)) + N' ' + CAST(SERVERPROPERTY('Edition') AS NVARCHAR(100))").fetchval()
        conn.close()
    except pyodbc.Error as e:
        raise SystemExit(f"Không kết nối được SQL Server '{args.server}':\n   {e}\n"
                         "Kiểm tra: dịch vụ SQL Server đang chạy, tên server/instance đúng (Express: localhost\\SQLEXPRESS), "
                         "tài khoản/mật khẩu nếu dùng SQL login.")
    say(f"   SQL Server {ver}")
    t_all = time.perf_counter()
    dbo, dbt = ROOT / "database_original", ROOT / "database_optimized"
    appdb = ROOT / "app" / "db-nhom"
    partdir = ROOT / "database" / "partition"

    if not args.chi_procedure:
        say("\n== Bước 1-2: tạo hai CSDL và bảng")
        for db in (ORIG, OPT):
            n = db_has_data(pyodbc, cs_master, db)
            if n >= 0 and args.tao_lai:
                drop_db(pyodbc, cs_master, db)
            elif n > 0:
                raise SystemExit(f"CSDL {db} đã có {n:,} hội viên. Chạy lại với --tao-lai để XÓA và tạo lại từ đầu, "
                                 "hoặc --chi-procedure để chỉ cài lại procedure.")
            elif n == 0:
                drop_db(pyodbc, cs_master, db)   # CSDL rỗng/dở dang từ lần chạy trước
        for f in ("0_CreateDatabase.sql", "1_CreateTables.sql", "2_AddConstraints.sql"):
            run_sql_file(pyodbc, cs_master, "master", dbo / f)
        for f in ("0_CreateDatabase.sql", "1_CreateTables.sql", "2_AddConstraints.sql"):
            run_sql_file(pyodbc, cs_master, "master", dbt / f)
        run_sql_file(pyodbc, cs_master, OPT, partdir / "1_CreatePartition.sql")   # partition của nhóm
        run_sql_file(pyodbc, cs_master, OPT, dbt / "4_Partition.sql")             # phần bổ sung

        say(f"\n== Bước 3: sinh {args.so_hoi_vien:,} hội viên và nạp vào cả hai CSDL (vài phút)")
        gen = ROOT / "scripts_database" / "sample_data" / "GenerateSampleData.py"
        cmd = [sys.executable, str(gen), "--members", str(args.so_hoi_vien), "--load",
               "--connection-string", odbc_cs(args, driver, ORIG), "--connection-string", odbc_cs(args, driver, OPT)]
        rc = subprocess.call(cmd)
        if rc != 0:
            raise SystemExit("Sinh/nạp dữ liệu bị lỗi (xem thông báo phía trên). Sửa lỗi rồi chạy lại với --tao-lai.")

    say("\n== Bước 4: thiết kế vật lý cho FitLifeHub")
    if args.chi_procedure:
        run_sql_file(pyodbc, cs_master, OPT, partdir / "1_CreatePartition.sql")
        run_sql_file(pyodbc, cs_master, OPT, dbt / "4_Partition.sql")
    for f in ("5_Index.sql", "6_Function.sql", "7_BangTongHop_Job.sql", "8_Trigger.sql"):
        run_sql_file(pyodbc, cs_master, OPT, dbt / f)

    say("\n== Bước 5: procedure của ứng dụng")
    run_sql_file(pyodbc, cs_master, ORIG, appdb / "01_app_chung.sql")
    run_sql_file(pyodbc, cs_master, OPT, appdb / "01_app_chung.sql")
    run_sql_file(pyodbc, cs_master, ORIG, appdb / "02_app_original.sql")
    run_sql_file(pyodbc, cs_master, OPT, appdb / "03_app_optimized.sql")
    if not args.bo_qua_demo:
        run_sql_file(pyodbc, cs_master, ORIG, appdb / "04_du_lieu_demo.sql")
        run_sql_file(pyodbc, cs_master, OPT, appdb / "04_du_lieu_demo.sql")

    say("\n== Bước 6: cấu hình ứng dụng")
    write_appsettings(args)

    conn = pyodbc.connect(cs_master, autocommit=True)
    say("\n== Số dòng các bảng lớn")
    for db in (ORIG, OPT):
        row = conn.execute(f"SELECT (SELECT COUNT(*) FROM [{db}].dbo.HOIVIEN), (SELECT COUNT(*) FROM [{db}].dbo.HOADON), "
                           f"(SELECT COUNT(*) FROM [{db}].dbo.CHECKIN), (SELECT COUNT(*) FROM [{db}].dbo.LICHHEN_PT)").fetchone()
        say(f"   {db:<20} hội viên {row[0]:>8,} | hóa đơn {row[1]:>8,} | check-in {row[2]:>9,} | lịch PT {row[3]:>8,}")
    conn.close()
    say(f"\nHOÀN TẤT sau {(time.perf_counter() - t_all) / 60:.1f} phút. Chạy ứng dụng:\n"
        "   cd app\\src\\FitLifeHub.Web\n   dotnet run --urls http://localhost:5080\n"
        "rồi mở http://localhost:5080")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
