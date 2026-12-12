"""Generate varied, repeatable FitLifeHub test data as related CSV files.

Generate files:
    python GenerateSampleData.py --members 70000 --invoices-per-member 5

Append a second dataset without reusing IDs or member contact numbers:
    python GenerateSampleData.py --id-prefix G2 --member-offset 70000 --output generated_data_g2

Optionally load them into a database whose schema and constraints already exist:
    python GenerateSampleData.py --members 70000 --load --connection-string "..."

Use a new ID prefix and member offset to append another dataset without
colliding with existing generated IDs or unique member contact numbers.
Rerunning with the same prefix and offset will hit key conflicts.
The optional database loader requires ``pyodbc``. CSV files are UTF-8 and are
written in foreign-key order; the default ID prefix is ``GEN``.
"""

from __future__ import annotations

import argparse
import csv
import random
import sys
from contextlib import ExitStack
from datetime import date, datetime, time, timedelta
from pathlib import Path
from typing import TextIO


TABLE_COLUMNS = {
    "CHINHANH": ("MaCN", "TenCN", "DiaChi", "SDT", "GioMoCua", "GioDongCua", "SucChua"),
    "DICHVU": ("MaDV", "TenDV", "NhomDV"),
    "CHINHANH_DICHVU": ("MaCN", "MaDV"),
    "GOIDICHVU": ("MaGoi", "TenGoi", "ThoiHan", "SoBuoiPT", "GiaTien", "TrangThai", "MaDV"),
    "SANPHAM": ("MaSP", "TenSP", "LoaiSP", "GiaBan"),
    "THIETBI": ("MaTB", "LoaiTB", "ViTri", "TrangThai", "MaCN"),
    "NHANVIEN": ("MaNV", "HoTen", "SDT", "ChucVu"),
    "LICHSU_CONGTAC": ("MaNV", "TuNgay", "DenNgay", "MaCN"),
    "LICHSU_LUONG": ("MaNV", "NgayHieuLuc", "LuongCoBan", "MucHoaHongBuoi"),
    "HOIVIEN": ("MaHV", "HoTen", "CCCD", "SDT", "Email", "GioiTinh", "NgaySinh", "NgayDangKy", "TrangThai"),
    "HANG": ("MaHang", "TenHang", "NguongDuoi", "NguongTren"),
    "LOYALTY": ("MaHV", "DiemThuong", "TongChiTieu12T", "NgayCapNhat", "MaHang"),
    "CHITIEU_KY": ("MaHV", "Ky", "SoTien"),
    "LICHSU_HANG": ("MaHV", "ThoiDiem", "HangCu", "HangMoi"),
    "HOADON": ("MaHD", "NgayLap", "GiamGia", "TongTien", "TrangThai", "MaHV", "MaNV"),
    "THANHTOAN": ("MaTT", "HinhThuc", "MaGiaoDich", "SoTien", "ThoiDiem", "KetQua", "MaHD"),
    "CT_HOADON": ("MaHD", "STT", "SoLuong", "DonGia", "MaGoi", "MaSP"),
    "HOANTIEN": ("MaPhieuHoan", "ThoiDiemYC", "LyDo", "SoTienHoan", "TrangThaiDuyet", "ThoiDiemDuyet", "MaHD", "MaNVThucHien", "MaNVPheDuyet"),
    "CT_HOANTIEN": ("MaPhieuHoan", "STT", "SoLuongHoan", "SoTienHoan"),
    "GOI_DANGKY": ("MaDK", "NgayBatDau", "SoBuoiPT", "SoBuoiConLai", "TrangThai", "MaHD", "STT"),
    "CHECKIN": ("MaCheckIn", "TGVao", "TGRa", "TuDongDong", "MaDK", "MaTB"),
    "DIEUCHINH_CHECKIN": ("MaCheckIn", "ThoiDiemDC", "LyDoDC", "MaNV"),
    "LICHHEN_PT": ("MaLH", "TGBatDau", "TGKetThuc", "TrangThai", "LyDoHuy", "TGHuy", "DiemDanhGia", "MaDK", "MaCN", "MaNV"),
    "TONKHO": ("MaCN", "MaSP", "SoLuongTon", "NguongToiThieu"),
    "NHATKY_TONKHO": ("MaNK", "LoaiThayDoi", "SLThayDoi", "ThoiDiem", "LyDo", "MaCN", "MaSP", "MaHD", "MaNV"),
}

LOAD_ORDER = tuple(TABLE_COLUMNS)

BRANCH_NAMES = (
    "FitLife Quan 1", "FitLife Thu Duc", "FitLife Quan 3", "FitLife Binh Thanh",
    "FitLife Go Vap", "FitLife Tan Binh", "FitLife Phu Nhuan", "FitLife Quan 7",
    "FitLife Ha Noi", "FitLife Da Nang",
)
FIRST_NAMES = ("An", "Binh", "Chi", "Dung", "Giang", "Ha", "Hieu", "Hoa", "Hung", "Khanh", "Lan", "Linh", "Long", "Mai", "Minh", "Nam", "Ngoc", "Phong", "Phuc", "Quan", "Thao", "Trang", "Tuan", "Vy")
LAST_NAMES = ("Nguyen", "Tran", "Le", "Pham", "Hoang", "Huynh", "Phan", "Vu", "Vo", "Dang", "Bui", "Do", "Ho", "Ngo")
PRODUCTS = (
    ("Nuoc uong", "Do uong", 10000, 30000),
    ("Khan tap", "Phu kien", 25000, 80000),
    ("Binh nuoc", "Phu kien", 80000, 250000),
    ("Gang tay tap", "Phu kien", 70000, 300000),
    ("Thanh protein", "Dinh duong", 30000, 120000),
    ("Ao the thao", "Trang phuc", 150000, 600000),
)
SERVICES = (("Tap gym", "Tap luyen"), ("Huan luyen ca nhan", "PT"), ("Yoga", "Lop nhom"), ("Boi loi", "The thao"))
PACKAGE_PRICES = (900000, 1500000, 2500000, 3500000, 5000000, 7200000, 9500000)
EMPLOYEE_ROLES = ("Quan ly", "Huan luyen vien", "Le tan", "Thu ngan", "Nhan vien kho")


def iso_day(value: date) -> str:
    return value.isoformat()


def iso_datetime(value: datetime) -> str:
    return value.strftime("%Y-%m-%d %H:%M:%S")


def make_datetime(rng: random.Random, start: date, day_count: int) -> datetime:
    day = start + timedelta(days=rng.randrange(day_count))
    return datetime.combine(day, time(rng.randrange(6, 22), rng.choice((0, 15, 30, 45))))


def make_name(rng: random.Random) -> str:
    return f"{rng.choice(LAST_NAMES)} {rng.choice(FIRST_NAMES)} {rng.choice(FIRST_NAMES)}"


def generate_data(
    output: Path,
    members: int,
    invoices_per_member: int,
    seed: int,
    id_prefix: str = "GEN",
    member_offset: int = 0,
) -> dict[str, int]:
    rng = random.Random(seed)
    output.mkdir(parents=True, exist_ok=True)
    counts = {table: 0 for table in TABLE_COLUMNS}
    invoice_headers: list[tuple[str, str, str, str, str, int]] = []

    with ExitStack() as stack:
        writers: dict[str, csv.DictWriter[str]] = {}
        for table, columns in TABLE_COLUMNS.items():
            file: TextIO = stack.enter_context((output / f"{table}.csv").open("w", encoding="utf-8", newline=""))
            writer = csv.DictWriter(file, fieldnames=columns)
            writer.writeheader()
            writers[table] = writer

        def emit(table: str, **row: object) -> None:
            writers[table].writerow(row)
            counts[table] += 1

        branch_ids = [f"{id_prefix}-CN-{i:03d}" for i in range(1, 11)]
        service_ids = [f"{id_prefix}-DV-{i:02d}" for i in range(1, len(SERVICES) + 1)]
        product_ids = [f"{id_prefix}-SP-{i:03d}" for i in range(1, 51)]
        employee_ids = [f"{id_prefix}-NV-{i:04d}" for i in range(1, 61)]
        pt_ids = employee_ids[:24]
        device_ids: list[str] = []
        package_ids: list[str] = []

        for i, branch_id in enumerate(branch_ids):
            emit(
                "CHINHANH", MaCN=branch_id, TenCN=BRANCH_NAMES[i],
                DiaChi=f"{10 + i} Duong Mau, Quan {i + 1}", SDT=f"028{10000000 + i:08d}",
                GioMoCua="05:30" if i % 2 else "06:00", GioDongCua="21:30" if i % 2 else "22:00",
                SucChua=100 + i * 15,
            )
        for i, (name, group) in enumerate(SERVICES, 1):
            emit("DICHVU", MaDV=service_ids[i - 1], TenDV=name, NhomDV=group)
        for branch_id in branch_ids:
            for service_id in service_ids:
                emit("CHINHANH_DICHVU", MaCN=branch_id, MaDV=service_id)

        for i in range(1, 51):
            name, group, low, high = PRODUCTS[(i - 1) % len(PRODUCTS)]
            product_id = product_ids[i - 1]
            emit("SANPHAM", MaSP=product_id, TenSP=f"{name} {i:02d}", LoaiSP=group, GiaBan=rng.randrange(low // 1000, high // 1000 + 1) * 1000)
            for branch_id in branch_ids:
                emit("TONKHO", MaCN=branch_id, MaSP=product_id, SoLuongTon=rng.randrange(0, 250), NguongToiThieu=rng.randrange(5, 31))

        for i, service_id in enumerate(service_ids):
            for tier_index, price in enumerate(PACKAGE_PRICES):
                package_id = f"{id_prefix}-GOI-{len(package_ids) + 1:04d}"
                package_ids.append(package_id)
                sessions = (0, 4, 8, 12, 24)[tier_index % 5]
                duration = (30, 90, 180, 365)[(tier_index + i) % 4]
                emit("GOIDICHVU", MaGoi=package_id, TenGoi=f"Goi {SERVICES[i][0]} {duration} ngay - {tier_index + 1}", ThoiHan=duration, SoBuoiPT=sessions, GiaTien=price, TrangThai="Dang ban", MaDV=service_id)

        for i, employee_id in enumerate(employee_ids):
            role = "Huan luyen vien" if i < len(pt_ids) else EMPLOYEE_ROLES[i % len(EMPLOYEE_ROLES)]
            emit("NHANVIEN", MaNV=employee_id, HoTen=make_name(rng), SDT=f"09{i + 10000000:08d}", ChucVu=role)
            branch_id = branch_ids[i % len(branch_ids)]
            emit("LICHSU_CONGTAC", MaNV=employee_id, TuNgay="2023-01-01", DenNgay="", MaCN=branch_id)
            emit("LICHSU_LUONG", MaNV=employee_id, NgayHieuLuc="2023-01-01", LuongCoBan=9000000 + (i % 8) * 1500000, MucHoaHongBuoi=150000 if role == "Huan luyen vien" else 0)

        for branch_id in branch_ids:
            for device_no in range(1, 6):
                device_id = f"{id_prefix}-TB-{len(device_ids) + 1:04d}"
                device_ids.append(device_id)
                emit("THIETBI", MaTB=device_id, LoaiTB=("May quet the", "May do than the", "May tap")[device_no % 3], ViTri=f"Khu tap {device_no}", TrangThai="Dang hoat dong", MaCN=branch_id)

        for i, (name, lower, upper) in enumerate((
            ("Dong", 0, 4999999), ("Bac", 5000000, 19999999), ("Vang", 20000000, 49999999), ("Kim cuong", 50000000, 999999999),
        ), 1):
            emit("HANG", MaHang=f"{id_prefix}-HANG-{i:02d}", TenHang=name, NguongDuoi=lower, NguongTren=upper)

        # Generate members and their loyalty history before the fact tables.
        member_ids = [f"{id_prefix}-HV-{member_offset + i:08d}" for i in range(1, members + 1)]
        member_registrations: dict[str, date] = {}
        for i, member_id in enumerate(member_ids, 1):
            member_number = member_offset + i
            registration = date(2023, 1, 1) + timedelta(days=rng.randrange(0, 1000))
            member_registrations[member_id] = registration
            birthday = registration - timedelta(days=rng.randrange(18 * 365, 66 * 365))
            phone = f"{member_number:010d}"
            email = f"member{member_number:08d}@example.test" if rng.random() >= 0.08 else ""
            status = rng.choices(("Đang hoạt động", "Tạm khóa", "Ngừng hoạt động"), weights=(85, 10, 5))[0]
            emit("HOIVIEN", MaHV=member_id, HoTen=make_name(rng), CCCD=f"{member_number:012d}", SDT=phone, Email=email, GioiTinh=rng.choice(("Nam", "Nữ", "Khác")), NgaySinh=iso_day(birthday), NgayDangKy=iso_day(registration), TrangThai=status)

            spend_rows = []
            for month_offset in sorted(rng.sample(range(12), k=rng.randrange(1, 7))):
                spend = rng.randrange(1, 1001) * 10000
                month = date(2025 + month_offset // 12, month_offset % 12 + 1, 1)
                spend_rows.append(spend)
                emit("CHITIEU_KY", MaHV=member_id, Ky=iso_day(month), SoTien=spend)
            total_spend = sum(spend_rows)
            if total_spend < 5000000:
                tier_index = 1
            elif total_spend < 20000000:
                tier_index = 2
            elif total_spend < 50000000:
                tier_index = 3
            else:
                tier_index = 4
            tier_id = f"{id_prefix}-HANG-{tier_index:02d}"
            emit("LOYALTY", MaHV=member_id, DiemThuong=total_spend // 10000, TongChiTieu12T=total_spend, NgayCapNhat="2025-12-31 23:59:59", MaHang=tier_id)
            emit("LICHSU_HANG", MaHV=member_id, ThoiDiem=f"{iso_day(registration)} 09:00:00", HangCu="", HangMoi=tier_id)

        invoice_index = 0
        registration_index = 0
        checkin_index = 0
        appointment_index = 0
        refund_index = 0
        payment_index = 0
        inventory_log_index = 0

        for member_number, member_id in enumerate(member_ids, 1):
            registration = member_registrations[member_id]
            branch_id = branch_ids[(member_number - 1) % len(branch_ids)]
            staff_id = employee_ids[(member_number - 1) % len(employee_ids)]
            invoice_start = max(registration, date(2024, 1, 1))
            invoice_day_count = (date(2026, 1, 1) - invoice_start).days
            for _ in range(invoices_per_member):
                invoice_index += 1
                invoice_id = f"{id_prefix}-HD-{invoice_index:012d}"
                created = make_datetime(rng, invoice_start, invoice_day_count)
                invoice_date = created.date()
                invoice_status = rng.choices(("Đã thanh toán", "Chờ thanh toán", "Đã hủy"), weights=(78, 14, 8))[0]
                line_count = rng.choices((1, 2, 3), weights=(55, 35, 10))[0]
                detail_total = 0
                package_for_registration: tuple[str, int, int] | None = None

                for line_number in range(1, line_count + 1):
                    if line_number == 1 and rng.random() < 0.58:
                        package_id = rng.choice(package_ids)
                        package_number = int(package_id.rsplit("-", 1)[1]) - 1
                        _, tier_index = divmod(package_number, len(PACKAGE_PRICES))
                        sessions = (0, 4, 8, 12, 24)[tier_index % 5]
                        price = PACKAGE_PRICES[tier_index]
                        quantity = 1
                        emit("CT_HOADON", MaHD=invoice_id, STT=line_number, SoLuong=quantity, DonGia=price, MaGoi=package_id, MaSP="")
                        detail_total += price
                        if invoice_status == "Đã thanh toán":
                            package_for_registration = (package_id, sessions, line_number)
                    else:
                        product_id = rng.choice(product_ids)
                        product_number = int(product_id.rsplit("-", 1)[1]) - 1
                        _, _, low, high = PRODUCTS[product_number % len(PRODUCTS)]
                        price = rng.randrange(low // 1000, high // 1000 + 1) * 1000
                        quantity = rng.randrange(1, 4)
                        emit("CT_HOADON", MaHD=invoice_id, STT=line_number, SoLuong=quantity, DonGia=price, MaGoi="", MaSP=product_id)
                        detail_total += price * quantity

                        inventory_log_index += 1
                        emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Xuat kho", SLThayDoi=-quantity, ThoiDiem=iso_datetime(created), LyDo="Xuat kho theo hoa don kiem thu", MaCN=branch_id, MaSP=product_id, MaHD=invoice_id, MaNV=staff_id)

                invoice_headers.append((invoice_id, iso_day(invoice_date), invoice_status, member_id, staff_id, detail_total))
                counts["HOADON"] += 1

                if invoice_status != "Chờ thanh toán":
                    payment_index += 1
                    payment_result = "Thành công" if invoice_status == "Đã thanh toán" else "Thất bại"
                    emit("THANHTOAN", MaTT=f"{id_prefix}-TT-{payment_index:012d}", HinhThuc=rng.choice(("Tiền mặt", "VNPay", "Thẻ")), MaGiaoDich=f"{id_prefix}-TXN-{payment_index:012d}", SoTien=max(detail_total, 1), ThoiDiem=iso_datetime(created + timedelta(minutes=rng.randrange(1, 90))), KetQua=payment_result, MaHD=invoice_id)

                if package_for_registration:
                    package_id, sessions, line_number = package_for_registration
                    registration_index += 1
                    registration_id = f"{id_prefix}-DK-{registration_index:012d}"
                    start_day = invoice_date + timedelta(days=rng.randrange(0, 15))
                    remaining = rng.randrange(sessions + 1) if sessions else 0
                    emit("GOI_DANGKY", MaDK=registration_id, NgayBatDau=iso_day(start_day), SoBuoiPT=sessions, SoBuoiConLai=remaining, TrangThai=rng.choice(("Dang hoat dong", "Tam ngung", "Het han")), MaHD=invoice_id, STT=line_number)

                    for _ in range(rng.randrange(0, 7)):
                        checkin_index += 1
                        checkin_time = make_datetime(rng, start_day, 120)
                        auto_closed = rng.random() >= 0.93
                        checkout_time = checkin_time + timedelta(minutes=rng.randrange(25, 151))
                        emit(
                            "CHECKIN",
                            MaCheckIn=f"{id_prefix}-CI-{checkin_index:012d}",
                            TGVao=iso_datetime(checkin_time),
                            TGRa=iso_datetime(checkout_time),
                            TuDongDong=int(auto_closed),
                            MaDK=registration_id,
                            MaTB=rng.choice(device_ids),
                        )
                        if rng.random() < 0.04:
                            emit("DIEUCHINH_CHECKIN", MaCheckIn=f"{id_prefix}-CI-{checkin_index:012d}", ThoiDiemDC=iso_datetime(checkin_time + timedelta(minutes=160)), LyDoDC="Dieu chinh du lieu kiem thu", MaNV=staff_id)

                    if sessions:
                        for _ in range(rng.randrange(0, min(sessions, 5) + 1)):
                            appointment_index += 1
                            start_time = make_datetime(rng, start_day, 90)
                            status = rng.choices(("Hoàn thành", "Đã đặt", "Đã hủy"), weights=(60, 30, 10))[0]
                            cancelled = status == "Đã hủy"
                            emit("LICHHEN_PT", MaLH=f"{id_prefix}-LH-{appointment_index:012d}", TGBatDau=iso_datetime(start_time), TGKetThuc=iso_datetime(start_time + timedelta(hours=1)), TrangThai=status, LyDoHuy="Hoi vien doi lich" if cancelled else "", TGHuy=iso_datetime(start_time - timedelta(hours=2)) if cancelled else "", DiemDanhGia=rng.randrange(1, 6) if status == "Hoàn thành" and rng.random() < 0.8 else "", MaDK=registration_id, MaCN=branch_id, MaNV=rng.choice(pt_ids))

                if rng.random() < 0.025 and invoice_status == "Đã thanh toán":
                    refund_index += 1
                    refund_id = f"{id_prefix}-HT-{refund_index:012d}"
                    refund_status = rng.choices(("Chờ duyệt", "Đã duyệt", "Từ chối"), weights=(30, 60, 10))[0]
                    request_time = created + timedelta(days=rng.randrange(1, 20))
                    approved = refund_status != "Chờ duyệt"
                    refund_amount = rng.randrange(1, max(detail_total // 1000, 2)) * 1000
                    emit("HOANTIEN", MaPhieuHoan=refund_id, ThoiDiemYC=iso_datetime(request_time), LyDo="Yeu cau hoan tien kiem thu", SoTienHoan=refund_amount, TrangThaiDuyet=refund_status, ThoiDiemDuyet=iso_datetime(request_time + timedelta(hours=4)) if approved else "", MaHD=invoice_id, MaNVThucHien=staff_id, MaNVPheDuyet=rng.choice(employee_ids) if approved else "")
                    emit("CT_HOANTIEN", MaPhieuHoan=refund_id, STT=1, SoLuongHoan=1, SoTienHoan=refund_amount)

        # Add varied inventory receipts after opening stock; these reference existing stock rows.
        for i in range(1, min(members, 5000) + 1):
            branch_id = branch_ids[(i - 1) % len(branch_ids)]
            product_id = product_ids[(i * 7 - 1) % len(product_ids)]
            inventory_log_index += 1
            emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Nhap kho", SLThayDoi=rng.randrange(1, 101), ThoiDiem=iso_datetime(make_datetime(rng, date(2024, 1, 1), 731)), LyDo="Nhap hang bo sung kiem thu", MaCN=branch_id, MaSP=product_id, MaHD="", MaNV=rng.choice(employee_ids))

    with (output / "HOADON.csv").open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=TABLE_COLUMNS["HOADON"])
        writer.writeheader()
        for header in invoice_headers:
            invoice_id, invoice_date, status, member_id, employee_id, total = header
            writer.writerow({
                "MaHD": invoice_id, "NgayLap": invoice_date, "GiamGia": 0,
                "TongTien": total, "TrangThai": status, "MaHV": member_id, "MaNV": employee_id,
            })

    return counts


def load_csvs(output: Path, connection_string: str, batch_size: int) -> None:
    try:
        import pyodbc
    except ImportError as exc:
        raise RuntimeError("Loading requires pyodbc. Install it with: python -m pip install pyodbc") from exc

    connection = pyodbc.connect(connection_string)
    try:
        cursor = connection.cursor()
        cursor.fast_executemany = False
        for table in LOAD_ORDER:
            columns = TABLE_COLUMNS[table]
            column_sql = ", ".join(f"[{column}]" for column in columns)
            placeholders = ", ".join("?" for _ in columns)
            statement = f"INSERT INTO dbo.[{table}] ({column_sql}) VALUES ({placeholders})"
            with (output / f"{table}.csv").open("r", encoding="utf-8", newline="") as file:
                rows: list[tuple[object, ...]] = []
                for row in csv.reader(file):
                    if not rows and row == list(columns):
                        continue
                    rows.append(tuple(value if value != "" else None for value in row))
                    if len(rows) >= batch_size:
                        cursor.executemany(statement, rows)
                        rows.clear()
                if rows:
                    cursor.executemany(statement, rows)
            print(f"Loaded dbo.{table}")
        connection.commit()
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate deterministic FitLifeHub test data in CSV format.")
    parser.add_argument("--members", type=int, default=70000, help="Number of generated members (default: 70000).")
    parser.add_argument("--invoices-per-member", type=int, default=5, help="Invoices per member (default: 5).")
    parser.add_argument("--id-prefix", default="GEN", help="Unique 1-3 character prefix for generated IDs (default: GEN).")
    parser.add_argument("--member-offset", type=int, default=0, help="Start member phone, CCCD, email, and ID numbering after this value.")
    parser.add_argument("--seed", type=int, default=20261206, help="Random seed for repeatable output.")
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "generated_data", help="Output directory for CSV files.")
    parser.add_argument("--load", action="store_true", help="Load generated CSVs into SQL Server after generation.")
    parser.add_argument("--connection-string", default="", help="ODBC connection string; required with --load.")
    parser.add_argument("--batch-size", type=int, default=1000, help="Rows per SQL Server executemany batch.")
    args = parser.parse_args()
    if args.members < 1:
        parser.error("--members must be at least 1")
    if not args.id_prefix.isascii() or not args.id_prefix.isalnum() or len(args.id_prefix) > 3:
        parser.error("--id-prefix must contain 1 to 3 ASCII letters or digits")
    args.id_prefix = args.id_prefix.upper()
    if args.member_offset < 0:
        parser.error("--member-offset cannot be negative")
    if args.member_offset + args.members > 99_999_999:
        parser.error("--member-offset plus --members cannot exceed the 8-digit member ID limit")
    if args.invoices_per_member < 1:
        parser.error("--invoices-per-member must be at least 1")
    if args.batch_size < 1:
        parser.error("--batch-size must be at least 1")
    if args.load and not args.connection_string:
        parser.error("--connection-string is required when --load is used")
    return args


def main() -> int:
    args = parse_args()
    counts = generate_data(
        args.output, args.members, args.invoices_per_member, args.seed,
        args.id_prefix, args.member_offset,
    )
    print(f"Generated CSV files in: {args.output.resolve()}")
    print(f"Seed: {args.seed}")
    print(f"ID prefix: {args.id_prefix}; member offset: {args.member_offset}")
    for table, count in counts.items():
        print(f"{table}: {count:,}")
    if args.load:
        load_csvs(args.output, args.connection_string, args.batch_size)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except RuntimeError as error:
        print(f"Error: {error}", file=sys.stderr)
        raise SystemExit(1) from error