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
import calendar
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
    "FitLife Ha Noi", "FitLife Da Nang", "FitLife Hai Phong", "FitLife Can Tho",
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
# Dich vu theo Giai doan 1: phong tap (Gym/Yoga/GroupX), PT 1-1, Spa/Sauna.
SERVICES = (("Gym", "Phòng tập"), ("Yoga", "Phòng tập"), ("GroupX", "Phòng tập"), ("PT 1-1", "PT"), ("Spa/Sauna", "Spa"))
PT_SERVICE_INDEX = 3                       # chi goi PT 1-1 co so buoi PT > 0
PT_SESSIONS = (4, 8, 12, 16, 24, 30, 36)   # so buoi PT theo bac gia (7 bac)
PT_PACKAGE_WEIGHT = 3                      # goi PT duoc chon nhieu hon de co du lich hen PT
PACKAGE_MONTHS = (3, 6, 12)                # thoi han goi tinh theo THANG, thuoc {3, 6, 12} (RB2 - Giai doan 1)
# Hang hoi vien theo Giai doan 1; chi tieu duoi nguong Silver thi chua co hang.
TIERS = (("Silver", 5000000, 19999999), ("Gold", 20000000, 49999999), ("Platinum", 50000000, 999999999))
# Moc "hom nay" cua du lieu: hoa don cuoi cung lap ngay 2025-12-31.
SNAPSHOT_DAY = date(2025, 12, 31)
LOYALTY_WINDOW_START = date(2025, 1, 1)       # 12 thang gan nhat tinh den SNAPSHOT_DAY
POINT_UNIT = 100000                         # 1 diem / 100.000 VND, lam tron xuong theo tung hoa don (RB17)
PEAK_HOURS = (17, 18, 19)                  # 17:00-20:00
CHECKIN_PEAK_SHARE = 0.63                  # ~63% luot check-in trong khung cao diem (Giai doan 1)
PT_PEAK_HOURS = (18, 19)                   # lich PT cao diem 18:00-20:00
PT_PEAK_SHARE = 0.30
OPEN_CHECKIN_RATE = 0.01                   # ti le goi dang hoat dong co 1 luot check-in dang mo vao hom nay
OFF_PEAK_HOURS = {h: [x for x in range(6, 22) if x not in h] for h in (PEAK_HOURS, PT_PEAK_HOURS)}
PACKAGE_PRICES = (900000, 1500000, 2500000, 3500000, 5000000, 7200000, 9500000)
EMPLOYEE_ROLES = ("Lễ tân", "Quản lý chi nhánh", "Nhân viên bán hàng")   # + "HLV"; theo RB2 (Giai doan 1)


def iso_day(value: date) -> str:
    return value.isoformat()


def iso_datetime(value: datetime) -> str:
    return value.strftime("%Y-%m-%d %H:%M:%S")


def make_datetime(rng: random.Random, start: date, day_count: int) -> datetime:
    day = start + timedelta(days=rng.randrange(day_count))
    return datetime.combine(day, time(rng.randrange(6, 22), rng.choice((0, 15, 30, 45))))


def make_name(rng: random.Random) -> str:
    return f"{rng.choice(LAST_NAMES)} {rng.choice(FIRST_NAMES)} {rng.choice(FIRST_NAMES)}"


def add_months(value: date, months: int) -> date:
    year, month_index = divmod(value.month - 1 + months, 12)
    year += value.year
    month = month_index + 1
    return date(year, month, min(value.day, calendar.monthrange(year, month)[1]))


def make_datetime_peak(rng: random.Random, start: date, day_count: int, peak_hours: tuple[int, ...], share: float) -> datetime:
    """Gio ngau nhien 6h-22h; xac suat `share` roi vao khung cao diem `peak_hours`."""
    day = start + timedelta(days=rng.randrange(day_count))
    if rng.random() < share:
        hour = rng.choice(peak_hours)
    else:
        hour = rng.choice(OFF_PEAK_HOURS[peak_hours])
    return datetime.combine(day, time(hour, rng.choice((0, 15, 30, 45))))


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

        branch_ids = [f"{id_prefix}-CN-{i:03d}" for i in range(1, len(BRANCH_NAMES) + 1)]
        service_ids = [f"{id_prefix}-DV-{i:02d}" for i in range(1, len(SERVICES) + 1)]
        product_ids = [f"{id_prefix}-SP-{i:03d}" for i in range(1, 51)]
        employee_ids = [f"{id_prefix}-NV-{i:04d}" for i in range(1, 121)]
        pt_ids = employee_ids[:72]                         # 6 HLV moi chi nhanh (nhan vien i thuoc chi nhanh i % 12)
        branch_hours: dict[str, tuple[int, int]] = {}      # MaCN -> (phut mo cua, phut dong cua)
        pt_by_branch: dict[str, list[str]] = {b: [] for b in branch_ids}
        staff_by_branch: dict[str, list[str]] = {b: [] for b in branch_ids}   # le tan / ban hang (lap hoa don)
        manager_by_branch: dict[str, str] = {}
        branch_devices: dict[str, list[str]] = {b: [] for b in branch_ids}
        stock_threshold: dict[tuple[str, str], int] = {}
        opening_base: dict[tuple[str, str], int] = {}      # ton cuoi ky truoc khi cong phieu nhap bo sung
        sold: dict[tuple[str, str], int] = {}
        received: dict[tuple[str, str], int] = {}
        returned: dict[tuple[str, str], int] = {}          # san pham hoan tra do phieu hoan tien duoc duyet
        device_ids: list[str] = []
        package_ids: list[str] = []
        package_service: dict[str, str] = {}               # MaGoi -> MaDV
        package_info: dict[str, tuple[int, int, int]] = {}   # MaGoi -> (gia, so buoi PT, thoi han thang)
        package_weights: list[int] = []

        for i, branch_id in enumerate(branch_ids):
            emit(
                "CHINHANH", MaCN=branch_id, TenCN=BRANCH_NAMES[i],
                DiaChi=f"{10 + i} Duong Mau, Quan {i + 1}", SDT=f"028{10000000 + i:08d}",
                GioMoCua="05:30" if i % 2 else "06:00", GioDongCua="21:30" if i % 2 else "22:00",
                SucChua=100 + i * 15,
            )
            branch_hours[branch_id] = (5 * 60 + 30, 21 * 60 + 30) if i % 2 else (6 * 60, 22 * 60)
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
                stock_threshold[(branch_id, product_id)] = rng.randrange(5, 31)
                opening_base[(branch_id, product_id)] = rng.randrange(0, 250)

        for i, service_id in enumerate(service_ids):
            for tier_index, price in enumerate(PACKAGE_PRICES):
                package_id = f"{id_prefix}-GOI-{len(package_ids) + 1:04d}"
                package_ids.append(package_id)
                sessions = PT_SESSIONS[tier_index] if i == PT_SERVICE_INDEX else 0   # chi goi PT 1-1 co buoi PT
                months = PACKAGE_MONTHS[(tier_index + i) % len(PACKAGE_MONTHS)]
                package_info[package_id] = (price, sessions, months)
                package_service[package_id] = service_id
                package_weights.append(PT_PACKAGE_WEIGHT if i == PT_SERVICE_INDEX else 1)
                emit("GOIDICHVU", MaGoi=package_id, TenGoi=f"Goi {SERVICES[i][0]} {months} thang - {tier_index + 1}", ThoiHan=months, SoBuoiPT=sessions, GiaTien=price, TrangThai="Đang bán", MaDV=service_id)

        for i, employee_id in enumerate(employee_ids):
            role = "HLV" if i < len(pt_ids) else EMPLOYEE_ROLES[((i - len(pt_ids)) // len(branch_ids)) % len(EMPLOYEE_ROLES)]
            emit("NHANVIEN", MaNV=employee_id, HoTen=make_name(rng), SDT=f"09{i + 10000000:08d}", ChucVu=role)
            branch_id = branch_ids[i % len(branch_ids)]
            emit("LICHSU_CONGTAC", MaNV=employee_id, TuNgay="2023-01-01", DenNgay="", MaCN=branch_id)
            if role == "HLV":
                pt_by_branch[branch_id].append(employee_id)
            elif role == "Quản lý chi nhánh":
                manager_by_branch[branch_id] = employee_id
            else:
                staff_by_branch[branch_id].append(employee_id)
            emit("LICHSU_LUONG", MaNV=employee_id, NgayHieuLuc="2023-01-01", LuongCoBan=9000000 + (i % 8) * 1500000, MucHoaHongBuoi=150000 if role == "HLV" else 0)

        for branch_id in branch_ids:
            for device_no in range(1, 6):
                device_id = f"{id_prefix}-TB-{len(device_ids) + 1:04d}"
                device_ids.append(device_id)
                branch_devices[branch_id].append(device_id)
                emit("THIETBI", MaTB=device_id, LoaiTB=("May quet the", "May do than the", "May tap")[device_no % 3], ViTri=f"Khu tap {device_no}", TrangThai="Đang hoạt động", MaCN=branch_id)

        for i, (name, lower, upper) in enumerate(TIERS, 1):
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

            # Chi tieu / diem / hang KHONG sinh ngau nhien ma tinh tu hoa don da thanh toan o cuoi vong lap hoi vien
            # (RB17). Cac lan goi rng duoi day chi de giu nguyen day so ngau nhien cua phien ban truoc,
            # nho do cac bang khac (CHECKIN, HOADON, ...) khong doi so voi du lieu da do truoc do.
            for _ in sorted(rng.sample(range(12), k=rng.randrange(1, 7))):
                rng.randrange(1, 1001)

        pt_busy: set[tuple[str, datetime]] = set()        # (HLV, gio bat dau) cua lich chua huy
        member_busy: set[tuple[str, datetime]] = set()    # (hoi vien, gio bat dau) cua lich chua huy
        members_open: set[str] = set()                    # hoi vien dang co luot check-in mo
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
            branch_staff = staff_by_branch[branch_id]
            staff_id = branch_staff[((member_number - 1) // len(branch_ids)) % len(branch_staff)]
            loyalty_events: list[tuple[datetime, date, int, int]] = []   # (thoi diem, ngay hoa don, +/- tien, +/- diem)
            service_end: dict[str, date] = {}                 # RB6: MaDV -> ngay het han cua goi gan nhat cua hoi vien nay
            invoice_start = max(registration, date(2024, 1, 1))
            invoice_day_count = (date(2026, 1, 1) - invoice_start).days
            for created in sorted(make_datetime(rng, invoice_start, invoice_day_count) for _ in range(invoices_per_member)):   # hoa don theo thu tu thoi gian
                invoice_index += 1
                invoice_id = f"{id_prefix}-HD-{invoice_index:012d}"
                invoice_date = created.date()
                invoice_status = rng.choices(("Đã thanh toán", "Chờ thanh toán", "Đã hủy"), weights=(78, 14, 8))[0]
                line_count = rng.choices((1, 2, 3), weights=(55, 35, 10))[0]
                detail_total = 0
                package_for_registration: tuple[str, int, int, int] | None = None
                invoice_lines: list[tuple[int, str, str, int, int]] = []   # (STT, loai, ma goi/sp, so luong, don gia)
                pending_sales: list[tuple[str, int]] = []   # dong san pham; chi ghi nhat ky "Ban" khi hoa don da thanh toan

                for line_number in range(1, line_count + 1):
                    if line_number == 1 and rng.random() < 0.58:
                        for _draw in range(8):     # uu tien dich vu hoi vien chua co goi con han (han che goi noi tiep xa trong tuong lai)
                            package_id = rng.choices(package_ids, weights=package_weights)[0]
                            if service_end.get(package_service[package_id], date.min) <= invoice_date:
                                break
                        price, sessions, months = package_info[package_id]
                        quantity = 1
                        emit("CT_HOADON", MaHD=invoice_id, STT=line_number, SoLuong=quantity, DonGia=price, MaGoi=package_id, MaSP="")
                        detail_total += price
                        invoice_lines.append((line_number, "goi", package_id, 1, price))
                        if invoice_status == "Đã thanh toán":
                            package_for_registration = (package_id, sessions, months, line_number)
                    else:
                        product_id = rng.choice(product_ids)
                        product_number = int(product_id.rsplit("-", 1)[1]) - 1
                        _, _, low, high = PRODUCTS[product_number % len(PRODUCTS)]
                        price = rng.randrange(low // 1000, high // 1000 + 1) * 1000
                        quantity = rng.randrange(1, 4)
                        emit("CT_HOADON", MaHD=invoice_id, STT=line_number, SoLuong=quantity, DonGia=price, MaGoi="", MaSP=product_id)
                        detail_total += price * quantity

                        pending_sales.append((product_id, quantity))
                        invoice_lines.append((line_number, "sp", product_id, quantity, price))

                final_invoice_status = invoice_status
                counts["HOADON"] += 1

                if invoice_status != "Chờ thanh toán":
                    payment_index += 1
                    payment_result = "Thành công" if invoice_status == "Đã thanh toán" else "Thất bại"
                    pay_time = created + timedelta(minutes=rng.randrange(1, 90))
                    emit("THANHTOAN", MaTT=f"{id_prefix}-TT-{payment_index:012d}", HinhThuc=rng.choice(("Tiền mặt", "VNPay", "Thẻ")), MaGiaoDich=f"{id_prefix}-TXN-{payment_index:012d}", SoTien=max(detail_total, 1), ThoiDiem=iso_datetime(pay_time), KetQua=payment_result, MaHD=invoice_id)
                    if invoice_status == "Đã thanh toán":
                        loyalty_events.append((pay_time, invoice_date, detail_total, detail_total // POINT_UNIT))
                        for sold_product, sold_quantity in pending_sales:
                            inventory_log_index += 1
                            sold[(branch_id, sold_product)] = sold.get((branch_id, sold_product), 0) + sold_quantity
                            emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Bán", SLThayDoi=-sold_quantity, ThoiDiem=iso_datetime(pay_time), LyDo="Xuat kho theo hoa don da thanh toan", MaCN=branch_id, MaSP=sold_product, MaHD=invoice_id, MaNV=staff_id)

                # Hoan tien (Giai doan 1, muc 2.2 / RB14): chon dong can hoan truoc khi sinh su dung goi.
                # Dong goi chi duoc hoan khi goi chua co check-in va chua co lich "Da hoan thanh" tai thoi diem yeu cau.
                refund_plan: dict | None = None
                refund_status = None
                pkg_refund = False
                if (invoice_status == "Đã thanh toán" and created.date() <= SNAPSHOT_DAY - timedelta(days=20)
                        and rng.random() < 0.025):
                    refund_status = rng.choices(("Chờ duyệt", "Đã duyệt", "Từ chối"), weights=(30, 60, 10))[0]
                    request_time = created + timedelta(days=rng.randrange(1, 20))
                    approve_time = request_time + timedelta(hours=4)
                    whole = rng.random() < 0.25                       # hoan het moi dong, du so luong
                    chosen = []
                    for stt, kind, ref, qty, unit in invoice_lines:
                        if whole or rng.random() < 0.5:
                            chosen.append((stt, kind, ref, qty if (whole or kind == "goi") else rng.randrange(1, qty + 1), unit))
                    if not chosen:
                        stt, kind, ref, qty, unit = invoice_lines[0]
                        chosen.append((stt, kind, ref, 1 if kind == "goi" else rng.randrange(1, qty + 1), unit))
                    refund_plan = {"lines": chosen, "request": request_time, "approve": approve_time}
                    pkg_refund = any(line[1] == "goi" for line in chosen)

                if package_for_registration:
                    package_id, sessions, months, line_number = package_for_registration
                    registration_index += 1
                    registration_id = f"{id_prefix}-DK-{registration_index:012d}"
                    start_day = invoice_date + timedelta(days=rng.randrange(0, 15))
                    service_id = package_service[package_id]
                    if service_id in service_end and start_day < service_end[service_id]:
                        start_day = service_end[service_id]        # RB6: goi gia han noi tiep ngay het han goi cu, khong chong lan
                    end_day = add_months(start_day, months)
                    service_end[service_id] = end_day
                    if end_day <= SNAPSHOT_DAY:
                        registration_status = "Hết hạn"
                    else:
                        registration_status = rng.choices(("Đang hoạt động", "Tạm ngưng"), weights=(92, 8))[0]
                    refund_cancel = pkg_refund and refund_status == "Đã duyệt"        # goi bi vo hieu hoa, lich PT chua dien ra bi huy
                    if refund_cancel:
                        registration_status = "Đã hủy"
                    ci_start = start_day                                               # moc bat dau duoc dung goi
                    if pkg_refund and refund_status == "Từ chối":
                        ci_start = max(start_day, refund_plan["request"].date() + timedelta(days=1))

                    # Check-in: chi trong thoi han goi va khong sau ngay du lieu (SNAPSHOT_DAY); 63% roi vao 17h-20h.
                    checkin_window = min(120, (end_day - ci_start).days, (SNAPSHOT_DAY - ci_start).days + 1)
                    if pkg_refund and refund_status in ("Đã duyệt", "Chờ duyệt"):
                        checkin_window = 0                                              # goi dang xin hoan chua duoc dung
                    last_checkout: datetime | None = None
                    if checkin_window >= 1:
                        for _ in range(rng.randrange(0, 7)):
                            checkin_index += 1
                            open_m, close_m = branch_hours[branch_id]
                            for _try in range(30):
                                checkin_time = make_datetime_peak(rng, ci_start, checkin_window, PEAK_HOURS, CHECKIN_PEAK_SHARE)
                                checkin_min = checkin_time.hour * 60 + checkin_time.minute
                                if open_m <= checkin_min <= close_m - 25:     # trong gio hoat dong, du it nhat 25 phut tap
                                    break
                            auto_closed = rng.random() >= 0.93
                            close_time = datetime.combine(checkin_time.date(), time(close_m // 60, close_m % 60))
                            checkout_time = min(checkin_time + timedelta(minutes=rng.randrange(25, 151)), close_time)
                            if last_checkout is None or checkout_time > last_checkout:
                                last_checkout = checkout_time
                            emit(
                                "CHECKIN",
                                MaCheckIn=f"{id_prefix}-CI-{checkin_index:012d}",
                                TGVao=iso_datetime(checkin_time),
                                TGRa=iso_datetime(checkout_time),
                                TuDongDong=int(auto_closed),
                                MaDK=registration_id,
                                MaTB=rng.choice(branch_devices[branch_id]),
                            )
                            if rng.random() < 0.04:
                                emit("DIEUCHINH_CHECKIN", MaCheckIn=f"{id_prefix}-CI-{checkin_index:012d}", ThoiDiemDC=iso_datetime(checkin_time + timedelta(minutes=160)), LyDoDC="Dieu chinh du lieu kiem thu", MaNV=staff_id)

                        # Luot check-in dang mo (TGRa NULL) vao "hom nay": toi da mot luot cho moi MaDK va moi hoi vien.
                        if (registration_status == "Đang hoạt động" and end_day > SNAPSHOT_DAY
                                and member_id not in members_open and rng.random() < OPEN_CHECKIN_RATE):
                            open_time = datetime.combine(SNAPSHOT_DAY, time(rng.choice(PEAK_HOURS), rng.choice((0, 15, 30, 45))))
                            if last_checkout is None or last_checkout < open_time:
                                checkin_index += 1
                                members_open.add(member_id)
                                emit("CHECKIN", MaCheckIn=f"{id_prefix}-CI-{checkin_index:012d}", TGVao=iso_datetime(open_time), TGRa="", TuDongDong=0, MaDK=registration_id, MaTB=rng.choice(branch_devices[branch_id]))

                    # Lich PT: HLV va hoi vien khong trung gio bat dau, khong giao nhau (RB12); lich huy khong chiem cho.
                    held_sessions = 0
                    pt_start = ci_start
                    if refund_cancel:
                        pt_start = max(start_day, refund_plan["approve"].date() + timedelta(days=2))   # huy som (>= 4 gio) nen khong tinh la da dung
                    pt_window = min(90, (end_day - pt_start).days)
                    if pkg_refund and refund_status == "Chờ duyệt":
                        pt_window = 0
                    if sessions and pt_window >= 1:
                        for _ in range(rng.randrange(0, min(sessions, 5) + 1)):
                            cancelled = refund_cancel or rng.random() < 0.12          # quyet dinh huy truoc khi tim cho (tranh lech ti le do bi tu choi)
                            for _attempt in range(40):
                                start_time = make_datetime_peak(rng, pt_start, pt_window, PT_PEAK_HOURS, PT_PEAK_SHARE)
                                if cancelled:
                                    status = "Đã hủy"
                                else:
                                    status = "Đã đặt" if start_time.date() > SNAPSHOT_DAY else "Đã hoàn thành"
                                pt_id = rng.choice(pt_by_branch[branch_id])          # HLV thuoc chi nhanh dang ky
                                steps = [timedelta(minutes=15 * k) for k in range(-3, 4)]
                                start_min = start_time.hour * 60 + start_time.minute
                                in_hours = branch_hours[branch_id][0] <= start_min and start_min + 60 <= branch_hours[branch_id][1]   # trong gio hoat dong
                                if in_hours and (cancelled or not (
                                    any((pt_id, start_time + s) in pt_busy for s in steps)
                                    or any((member_id, start_time + s) in member_busy for s in steps)
                                )):
                                    break
                            else:
                                continue  # khong tim duoc cho trong: bo lich nay
                            late_cancel = cancelled and not refund_cancel and rng.random() < 0.25   # huy muon (< 4 gio) van tinh la da dung buoi (RB10)
                            if not cancelled:
                                pt_busy.add((pt_id, start_time))
                                member_busy.add((member_id, start_time))
                            if (not cancelled) or late_cancel:
                                held_sessions += 1
                            appointment_index += 1
                            cancel_time = refund_plan["approve"] if refund_cancel else start_time - timedelta(hours=2 if late_cancel else 8)
                            emit("LICHHEN_PT", MaLH=f"{id_prefix}-LH-{appointment_index:012d}", TGBatDau=iso_datetime(start_time), TGKetThuc=iso_datetime(start_time + timedelta(hours=1)), TrangThai=status, LyDoHuy=("Hoan tien goi" if refund_cancel else "Hoi vien doi lich") if cancelled else "", TGHuy=iso_datetime(cancel_time) if cancelled else "", DiemDanhGia=rng.randrange(1, 6) if status == "Đã hoàn thành" and rng.random() < 0.8 else "", MaDK=registration_id, MaCN=branch_id, MaNV=pt_id)

                    emit("GOI_DANGKY", MaDK=registration_id, NgayBatDau=iso_day(start_day), SoBuoiPT=sessions, SoBuoiConLai=max(sessions - held_sessions, 0), TrangThai=registration_status, MaHD=invoice_id, STT=line_number)

                if refund_plan:
                    refund_index += 1
                    refund_id = f"{id_prefix}-HT-{refund_index:012d}"
                    approved = refund_status != "Chờ duyệt"
                    request_time, approve_time = refund_plan["request"], refund_plan["approve"]
                    refund_amount = sum(q * unit for _, _, _, q, unit in refund_plan["lines"])
                    emit("HOANTIEN", MaPhieuHoan=refund_id, ThoiDiemYC=iso_datetime(request_time), LyDo="Yeu cau hoan tien kiem thu", SoTienHoan=refund_amount, TrangThaiDuyet=refund_status, ThoiDiemDuyet=iso_datetime(approve_time) if approved else "", MaHD=invoice_id, MaNVThucHien=staff_id, MaNVPheDuyet=manager_by_branch[branch_id] if approved else "")
                    for stt, kind, ref, q, unit in refund_plan["lines"]:
                        emit("CT_HOANTIEN", MaPhieuHoan=refund_id, STT=stt, SoLuongHoan=q, SoTienHoan=q * unit)   # STT = STT dong CT_HOADON duoc hoan
                    if refund_status == "Đã duyệt":
                        loyalty_events.append((approve_time, invoice_date, -refund_amount, -(refund_amount // POINT_UNIT)))
                        for stt, kind, ref, q, unit in refund_plan["lines"]:
                            if kind == "sp":     # cong lai ton kho cho san pham tra
                                inventory_log_index += 1
                                returned[(branch_id, ref)] = returned.get((branch_id, ref), 0) + q
                                emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Hoàn trả", SLThayDoi=q, ThoiDiem=iso_datetime(approve_time), LyDo="Hoan tra theo phieu hoan tien", MaCN=branch_id, MaSP=ref, MaHD=invoice_id, MaNV=staff_id)
                        everything = len(refund_plan["lines"]) == len(invoice_lines) and all(
                            q == line[3] for (_, _, _, q, _), line in zip(refund_plan["lines"], invoice_lines))
                        final_invoice_status = "Hoàn toàn bộ" if everything else "Hoàn một phần"

                invoice_headers.append((invoice_id, iso_day(invoice_date), final_invoice_status, member_id, staff_id, detail_total))

            # RB17: CHITIEU_KY = tong hoa don da thanh toan theo thang (tru hoan tien da duyet), chi giu cac ky trong
            # 12 thang gan nhat (>= LOYALTY_WINDOW_START); DiemThuong = tong tung hoa don // 100.000 (khong am);
            # TongChiTieu12T = tong cac ky; hang theo nguong; LICHSU_HANG ghi moi lan doi hang.
            monthly: dict[date, int] = {}
            for _, event_day, money, _ in loyalty_events:
                if event_day >= LOYALTY_WINDOW_START:
                    key_month = event_day.replace(day=1)
                    monthly[key_month] = monthly.get(key_month, 0) + money
            for key_month in sorted(monthly):
                if monthly[key_month] > 0:
                    emit("CHITIEU_KY", MaHV=member_id, Ky=iso_day(key_month), SoTien=monthly[key_month])
            total_spend = sum(v for v in monthly.values() if v > 0)
            points = 0
            running = 0
            current_tier = 0
            tier_changes: list[tuple[datetime, int, int]] = []        # (thoi diem, hang cu, hang moi)
            for event_time, event_day, money, event_points in sorted(loyalty_events, key=lambda e: e[0]):
                points = max(points + event_points, 0)
                if event_day >= LOYALTY_WINDOW_START:
                    running += money
                new_tier = 0
                for index, (_, lower, upper) in enumerate(TIERS, 1):
                    if lower <= running <= upper:
                        new_tier = index
                if new_tier != current_tier:
                    tier_changes.append((event_time, current_tier, new_tier))
                    current_tier = new_tier
            tier_index = 0
            for index, (_, lower, upper) in enumerate(TIERS, 1):
                if lower <= total_spend <= upper:
                    tier_index = index
            tier_id = f"{id_prefix}-HANG-{tier_index:02d}" if tier_index else ""
            emit("LOYALTY", MaHV=member_id, DiemThuong=points, TongChiTieu12T=total_spend, NgayCapNhat="2025-12-31 23:59:59", MaHang=tier_id)
            if tier_index:
                last_emitted = 0
                for change_time, _old, new_tier in tier_changes:
                    if new_tier and new_tier != last_emitted:
                        emit("LICHSU_HANG", MaHV=member_id, ThoiDiem=iso_datetime(change_time),
                             HangCu=f"{id_prefix}-HANG-{last_emitted:02d}" if last_emitted else "",
                             HangMoi=f"{id_prefix}-HANG-{new_tier:02d}")
                        last_emitted = new_tier

        # Add varied inventory receipts after opening stock; these reference existing stock rows.
        for i in range(1, min(members, 5000) + 1):
            branch_id = branch_ids[(i - 1) % len(branch_ids)]
            product_id = product_ids[(i * 7 - 1) % len(product_ids)]
            inventory_log_index += 1
            import_quantity = rng.randrange(1, 101)
            received[(branch_id, product_id)] = received.get((branch_id, product_id), 0) + import_quantity
            emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Nhập", SLThayDoi=import_quantity, ThoiDiem=iso_datetime(make_datetime(rng, date(2024, 1, 1), 731)), LyDo="Nhap hang bo sung kiem thu", MaCN=branch_id, MaSP=product_id, MaHD="", MaNV=rng.choice(staff_by_branch[branch_id]))

        # Ton dau ky + doi chieu: SoLuongTon = tong SLThayDoi cua nhat ky (ton dau ky du de khong bao gio am).
        for branch_id in branch_ids:
            for product_id in product_ids:
                key = (branch_id, product_id)
                base = opening_base[key]
                inventory_log_index += 1
                emit("NHATKY_TONKHO", MaNK=f"{id_prefix}-NK-{inventory_log_index:012d}", LoaiThayDoi="Nhập", SLThayDoi=sold.get(key, 0) + base, ThoiDiem="2024-01-01 00:00:00", LyDo="Ton dau ky", MaCN=branch_id, MaSP=product_id, MaHD="", MaNV=manager_by_branch[branch_id])
                emit("TONKHO", MaCN=branch_id, MaSP=product_id, SoLuongTon=base + received.get(key, 0) + returned.get(key, 0), NguongToiThieu=stock_threshold[key])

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