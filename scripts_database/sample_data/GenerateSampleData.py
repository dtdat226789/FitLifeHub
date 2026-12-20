"""Sinh dữ liệu mẫu FitLife Hub (bản 2, có ràng buộc nghiệp vụ) và nạp vào SQL Server.

Khác với bản 1:
  * 12 chi nhánh như đề, giá trị trạng thái có dấu đúng với CHECK của 2_AddConstraints.sql.
  * Dữ liệu trải 24 tháng tính đến --end-date (mặc định: hôm nay), nên luôn có gói còn hạn để demo.
  * Mỗi nhân viên thuộc đúng 1 chi nhánh tại mỗi thời điểm; khoảng 10% HLV điều chuyển giữa kỳ
    (3 người điều chuyển giữa tháng trước) để minh họa vấn đề 5.
  * Lịch PT: HLV của đúng chi nhánh tại ngày tập, không trùng giờ HLV, không trùng ngày hội viên,
    SoBuoiConLai = SoBuoiPT - số buổi đã dùng/đã đặt; lịch quá khứ là Đã hoàn thành/Đã hủy.
  * Check-in: trong thời hạn gói, trong giờ mở cửa, tại chi nhánh có dịch vụ của gói, bằng cửa quay/quầy lễ tân.
  * CHITIEU_KY, LOYALTY, LICHSU_HANG tính từ chính các hóa đơn đã thanh toán (Silver/Gold/Platinum).
  * TONKHO = tổng NHATKY_TONKHO (nhập đầu kỳ + nhập bổ sung đầu tháng - xuất bán + nhập trả), không âm.

Chỉ sinh file CSV:
    python GenerateSampleData.py
Sinh và nạp vào cả hai CSDL (cùng một bộ dữ liệu):
    python GenerateSampleData.py --load ^
        --connection-string "Driver={ODBC Driver 18 for SQL Server};Server=localhost;Database=FitLifeHub_Original;Trusted_Connection=yes;TrustServerCertificate=yes" ^
        --connection-string "Driver={ODBC Driver 18 for SQL Server};Server=localhost;Database=FitLifeHub;Trusted_Connection=yes;TrustServerCertificate=yes"

Nạp vào CSDL rỗng (vừa chạy 1_CreateTables + 2_AddConstraints, hoặc 3_Reset). Cần: pip install pyodbc.
"""

from __future__ import annotations

import argparse
import csv
import random
import sys
import time as clock
from collections import defaultdict
from contextlib import ExitStack
from datetime import date, datetime, time, timedelta
from decimal import Decimal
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

# (tên, địa chỉ, giờ mở, giờ đóng, sức chứa, dịch vụ có tại chi nhánh)
BRANCHES = (
    ("FitLife Quận 1", "12 Lê Lợi, Quận 1, TP.HCM", "05:30", "22:00", 260, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Quận 3", "88 Võ Văn Tần, Quận 3, TP.HCM", "05:30", "22:00", 220, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Quận 7", "15 Nguyễn Lương Bằng, Quận 7, TP.HCM", "06:00", "22:00", 240, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Thủ Đức", "201 Võ Văn Ngân, TP. Thủ Đức, TP.HCM", "06:00", "21:30", 200, "GYM YOGA PT"),
    ("FitLife Bình Thạnh", "45 Xô Viết Nghệ Tĩnh, Bình Thạnh, TP.HCM", "05:30", "22:00", 180, "GYM GROUPX PT"),
    ("FitLife Tân Bình", "310 Cộng Hòa, Tân Bình, TP.HCM", "06:00", "22:00", 200, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Hoàn Kiếm", "22 Tràng Tiền, Hoàn Kiếm, Hà Nội", "05:30", "22:00", 240, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Cầu Giấy", "136 Xuân Thủy, Cầu Giấy, Hà Nội", "06:00", "21:30", 210, "GYM YOGA PT"),
    ("FitLife Hải Châu", "99 Bạch Đằng, Hải Châu, Đà Nẵng", "05:30", "21:30", 180, "GYM YOGA GROUPX PT SPA"),
    ("FitLife Ninh Kiều", "50 Hòa Bình, Ninh Kiều, Cần Thơ", "06:00", "21:30", 150, "GYM GROUPX PT"),
    ("FitLife Lê Chân", "18 Tô Hiệu, Lê Chân, Hải Phòng", "06:00", "21:30", 160, "GYM YOGA PT SPA"),
    ("FitLife Nha Trang", "7 Trần Phú, Nha Trang, Khánh Hòa", "05:30", "22:00", 170, "GYM YOGA GROUPX PT"),
)
SERVICES = (  # (khóa, tên dịch vụ, nhóm)
    ("GYM", "Phòng tập Gym", "Gym"),
    ("YOGA", "Lớp Yoga", "Yoga"),
    ("GROUPX", "Lớp nhóm GroupX", "GroupX"),
    ("PT", "Huấn luyện cá nhân 1-1", "PT"),
    ("SPA", "Spa/Sauna", "Spa"),
)
PACKAGES = (  # (khóa dịch vụ, tên gói, thời hạn ngày, số buổi PT, giá)
    ("GYM", "Gym 1 tháng", 30, 0, 600000), ("GYM", "Gym 3 tháng", 90, 0, 1500000),
    ("GYM", "Gym 6 tháng", 180, 0, 2700000), ("GYM", "Gym 12 tháng", 365, 0, 4800000),
    ("YOGA", "Yoga 3 tháng", 90, 0, 1800000), ("YOGA", "Yoga 6 tháng", 180, 0, 3200000),
    ("YOGA", "Yoga 12 tháng", 365, 0, 5800000),
    ("GROUPX", "GroupX 3 tháng", 90, 0, 1600000), ("GROUPX", "GroupX 6 tháng", 180, 0, 2900000),
    ("GROUPX", "GroupX 12 tháng", 365, 0, 5200000),
    ("PT", "PT 1-1 12 buổi", 90, 12, 4800000), ("PT", "PT 1-1 24 buổi", 180, 24, 9000000),
    ("PT", "PT 1-1 36 buổi", 270, 36, 12600000),
    ("SPA", "Vé Spa/Sauna 1 tháng", 30, 0, 900000), ("SPA", "Spa/Sauna 3 tháng", 90, 0, 2400000),
)
PRODUCTS = (  # (tên, loại, giá thấp, giá cao)
    ("Whey Protein Gold 2lbs", "Whey protein", 900000, 1300000), ("Whey Isolate 5lbs", "Whey protein", 1900000, 2600000),
    ("Mass Gainer 6lbs", "Whey protein", 1100000, 1600000), ("BCAA 400g", "Thực phẩm bổ sung", 450000, 750000),
    ("Creatine 300g", "Thực phẩm bổ sung", 400000, 650000), ("Pre-workout 30 lần", "Thực phẩm bổ sung", 500000, 850000),
    ("Thanh protein", "Thực phẩm bổ sung", 35000, 60000), ("Nước điện giải", "Đồ uống", 15000, 30000),
    ("Bình nước 750ml", "Phụ kiện", 90000, 250000), ("Bình lắc shaker", "Phụ kiện", 80000, 180000),
    ("Thảm yoga 6mm", "Phụ kiện", 250000, 650000), ("Găng tay tập", "Phụ kiện", 120000, 350000),
    ("Khăn tập", "Phụ kiện", 50000, 120000), ("Dây kháng lực", "Phụ kiện", 90000, 260000),
    ("Đai lưng tập", "Phụ kiện", 300000, 800000), ("Áo thể thao", "Trang phục", 180000, 450000),
    ("Quần thể thao", "Trang phục", 200000, 500000),
)
HO = ("Nguyễn", "Trần", "Lê", "Phạm", "Hoàng", "Huỳnh", "Phan", "Vũ", "Võ", "Đặng", "Bùi", "Đỗ", "Hồ", "Ngô", "Dương", "Lý")
DEM_NAM = ("Văn", "Hữu", "Đức", "Minh", "Quang", "Thành", "Anh", "Gia", "Tuấn", "Hoàng")
DEM_NU = ("Thị", "Ngọc", "Thu", "Minh", "Thanh", "Phương", "Bảo", "Khánh", "Mai", "Diệu")
TEN_NAM = ("An", "Bình", "Cường", "Dũng", "Đạt", "Hiếu", "Hùng", "Khoa", "Kiệt", "Long", "Nam", "Phú", "Phúc", "Quân", "Sơn", "Thành", "Tiến", "Trung", "Tùng", "Vinh")
TEN_NU = ("Anh", "Châu", "Chi", "Giang", "Hà", "Hạnh", "Hoa", "Hương", "Lan", "Linh", "Mai", "My", "Ngân", "Nhi", "Phương", "Quyên", "Thảo", "Trang", "Uyên", "Vy")
# Hạng theo tổng chi tiêu 12 tháng (đề: Silver - Gold - Platinum). Ngưỡng đã chốt 20/12/2026: Gold từ 10 triệu, Platinum từ 30 triệu.
TIERS = (("Silver", 0, 9_999_999), ("Gold", 10_000_000, 29_999_999), ("Platinum", 30_000_000, 999_999_999_999))
STAFF_PER_BRANCH = (("Quản lý chi nhánh", 1), ("Lễ tân", 2), ("Nhân viên bán hàng", 1), ("Huấn luyện viên", 8))
SELLERS = ("Lễ tân", "Nhân viên bán hàng", "Quản lý chi nhánh")
CANCEL_REASONS = ("Hội viên bận việc đột xuất", "Hội viên bị ốm", "Đổi sang khung giờ khác", "Kẹt xe, không đến kịp")


def d_iso(v: date) -> str:
    return v.isoformat()


def dt_iso(v: datetime) -> str:
    return v.strftime("%Y-%m-%d %H:%M:%S")


def month_start(v: date) -> date:
    return v.replace(day=1)


def add_months(v: date, n: int) -> date:
    y, m = divmod(v.year * 12 + v.month - 1 + n, 12)
    return date(y, m + 1, 1)


def parse_hm(s: str) -> time:
    h, m = s.split(":")
    return time(int(h), int(m))


def generate_data(output: Path, members: int, invoices_per_member: int, seed: int, id_prefix: str = "GEN",
                  member_offset: int = 0, end_date: date | None = None, months: int = 24,
                  visits_per_week: float = 0.35) -> dict[str, int]:
    rng = random.Random(seed)
    P = id_prefix
    seq: dict[str, int] = defaultdict(int)

    def next_id(kind: str, width: int) -> str:
        seq[kind] += 1
        return f"{P}-{kind}-{seq[kind]:0{width}d}"

    def make_name(female: bool) -> str:
        if female:
            return f"{rng.choice(HO)} {rng.choice(DEM_NU)} {rng.choice(TEN_NU)}"
        return f"{rng.choice(HO)} {rng.choice(DEM_NAM)} {rng.choice(TEN_NAM)}"

    end = end_date or date.today()
    start = add_months(month_start(end), -months)          # ngày đầu kỳ dữ liệu
    staff_start = start - timedelta(days=400)
    total_days = (end - start).days
    output.mkdir(parents=True, exist_ok=True)
    counts = {t: 0 for t in TABLE_COLUMNS}
    deferred: dict[str, list[dict]] = {"HOADON": [], "TONKHO": []}   # ghi ra file sau cùng

    with ExitStack() as stack:
        writers: dict[str, csv.DictWriter] = {}
        for table, columns in TABLE_COLUMNS.items():
            if table not in deferred:
                f: TextIO = stack.enter_context((output / f"{table}.csv").open("w", encoding="utf-8", newline=""))
                writers[table] = csv.DictWriter(f, fieldnames=columns)
                writers[table].writeheader()

        def emit(table: str, **row: object) -> None:
            if table in deferred:
                deferred[table].append(row)
            else:
                writers[table].writerow(row)
            counts[table] += 1

        # ---------------- Danh mục ----------------
        branch_ids = [f"{P}-CN-{i:03d}" for i in range(1, len(BRANCHES) + 1)]
        open_close: list[tuple[time, time]] = []
        branch_svcs: list[set[str]] = []
        svc_id = {k: f"{P}-DV-{i:02d}" for i, (k, _, _) in enumerate(SERVICES, 1)}
        for i, (ten, dc, mo, dong, suc, dvs) in enumerate(BRANCHES):
            emit("CHINHANH", MaCN=branch_ids[i], TenCN=ten, DiaChi=dc, SDT=f"028{3800000 + i * 1111:07d}",
                 GioMoCua=mo, GioDongCua=dong, SucChua=suc)
            open_close.append((parse_hm(mo), parse_hm(dong)))
            branch_svcs.append(set(dvs.split()))
        for k, ten, nhom in SERVICES:
            emit("DICHVU", MaDV=svc_id[k], TenDV=ten, NhomDV=nhom)
        for i, b in enumerate(branch_ids):
            for k, _, _ in SERVICES:
                if k in branch_svcs[i]:
                    emit("CHINHANH_DICHVU", MaCN=b, MaDV=svc_id[k])
        branches_with = {k: [i for i in range(len(branch_ids)) if k in branch_svcs[i]] for k, _, _ in SERVICES}

        pk_by_svc: dict[str, list[tuple]] = defaultdict(list)   # (MaGoi, svc, thoihan, sobuoi, gia)
        for i, (k, ten, th, sb, gia) in enumerate(PACKAGES, 1):
            ma = f"{P}-GOI-{i:04d}"
            pk_by_svc[k].append((ma, k, th, sb, gia))
            emit("GOIDICHVU", MaGoi=ma, TenGoi=ten, ThoiHan=th, SoBuoiPT=sb, GiaTien=gia, TrangThai="Đang bán", MaDV=svc_id[k])

        products: list[tuple[str, int]] = []
        for i, (ten, loai, lo, hi) in enumerate(PRODUCTS, 1):
            ma = f"{P}-SP-{i:03d}"
            gia = rng.randrange(lo // 1000, hi // 1000 + 1) * 1000
            products.append((ma, gia))
            emit("SANPHAM", MaSP=ma, TenSP=ten, LoaiSP=loai, GiaBan=gia)

        # Thiết bị: 3 cửa quay + 1 máy quét ở quầy lễ tân dùng để check-in; thiết bị tập không dùng check-in
        checkin_devices: list[list[str]] = []
        for i, b in enumerate(branch_ids):
            devs = []
            for loai, vitri in (("Cửa quay QR", "Cổng chính 1"), ("Cửa quay QR", "Cổng chính 2"),
                                ("Cửa quay QR", "Cổng phụ"), ("Máy quét thẻ", "Quầy lễ tân")):
                ma = next_id("TB", 4)
                devs.append(ma)
                emit("THIETBI", MaTB=ma, LoaiTB=loai, ViTri=vitri, TrangThai="Đang hoạt động", MaCN=b)
            checkin_devices.append(devs)
            for loai, vitri in (("Máy chạy bộ", "Khu cardio"), ("Giàn tạ đa năng", "Khu tạ")):
                emit("THIETBI", MaTB=next_id("TB", 4), LoaiTB=loai, ViTri=vitri, TrangThai="Đang hoạt động", MaCN=b)
            if i == 0:  # 1 cửa đang bảo trì để demo lỗi 50103
                emit("THIETBI", MaTB=next_id("TB", 4), LoaiTB="Cửa quay QR", ViTri="Cổng VIP", TrangThai="Bảo trì", MaCN=b)

        # ---------------- Nhân sự, lương, lịch sử công tác ----------------
        assign: dict[str, list[tuple[date, date | None, int]]] = {}   # (TuNgay, DenNgay không tính, chi nhánh)
        role_of: dict[str, str] = {}
        staff_no = 0
        for bi in range(len(branch_ids)):
            for role, n in STAFF_PER_BRANCH:
                for _ in range(n):
                    staff_no += 1
                    ma = f"{P}-NV-{staff_no:04d}"
                    hlv = role == "Huấn luyện viên"
                    emit("NHANVIEN", MaNV=ma, HoTen=make_name(rng.random() < (0.35 if hlv else 0.6)),
                         SDT=f"09{12000000 + staff_no:08d}", ChucVu=role)
                    role_of[ma] = role
                    assign[ma] = [(staff_start, None, bi)]
                    luong = (rng.randrange(80, 121) if hlv else rng.randrange(70, 181)) * 100000
                    hh = rng.choice((150000, 200000, 250000)) if hlv else 0
                    emit("LICHSU_LUONG", MaNV=ma, NgayHieuLuc=d_iso(staff_start), LuongCoBan=luong, MucHoaHongBuoi=hh)
                    if rng.random() < 0.3:  # tăng lương giữa kỳ
                        ngay = start + timedelta(days=rng.randrange(30, total_days - 30))
                        emit("LICHSU_LUONG", MaNV=ma, NgayHieuLuc=d_iso(ngay), LuongCoBan=int(round(luong * 1.1, -5)),
                             MucHoaHongBuoi=hh + (20000 if hlv else 0))

        hlv_ids = [m for m, r in role_of.items() if r == "Huấn luyện viên"]
        other_ids = [m for m, r in role_of.items() if r != "Huấn luyện viên"]
        movers = rng.sample(hlv_ids, max(3, len(hlv_ids) // 10)) + rng.sample(other_ids, 2)
        prev_month = add_months(month_start(end), -1)
        for k, ma in enumerate(movers):
            if k < 3:   # 3 HLV chuyển giữa tháng trước: hoa hồng tháng đó tách ở 2 chi nhánh
                ngay = prev_month + timedelta(days=rng.randrange(9, 20))
            else:
                ngay = start + timedelta(days=rng.randrange(60, total_days - 20))
            old_bi = assign[ma][0][2]
            new_bi = rng.choice([i for i in range(len(branch_ids)) if i != old_bi])
            assign[ma] = [(staff_start, ngay, old_bi), (ngay, None, new_bi)]
        for ma, periods in assign.items():
            for tu, den, bi in periods:
                emit("LICHSU_CONGTAC", MaNV=ma, TuNgay=d_iso(tu), DenNgay=d_iso(den) if den else "", MaCN=branch_ids[bi])

        staff_of_branch: dict[int, list[str]] = defaultdict(list)
        for ma, periods in assign.items():
            for _, _, bi in periods:
                if ma not in staff_of_branch[bi]:
                    staff_of_branch[bi].append(ma)

        def branch_of(ma: str, day: date) -> int:
            for tu, den, bi in assign[ma]:
                if tu <= day and (den is None or day < den):
                    return bi
            return -1

        staff_cache: dict[tuple, list[str]] = {}

        def staff_at(bi: int, day: date, roles: tuple[str, ...]) -> list[str]:
            key = (bi, day, roles)
            v = staff_cache.get(key)
            if v is None:
                v = [m for m in staff_of_branch[bi] if role_of[m] in roles and branch_of(m, day) == bi]
                staff_cache[key] = v
            return v

        tier_ids = [f"{P}-HANG-{i:02d}" for i in range(1, len(TIERS) + 1)]
        for i, (ten, lo, hi) in enumerate(TIERS):
            emit("HANG", MaHang=tier_ids[i], TenHang=ten, NguongDuoi=lo, NguongTren=hi)

        def tier_of(total: int) -> str:
            idx = 0
            for i, (_, lo, _) in enumerate(TIERS):
                if total >= lo:
                    idx = i
            return tier_ids[idx]

        # ---------------- Hội viên, hóa đơn, gói, check-in, lịch PT ----------------
        hlv_busy: set[tuple[str, int, int]] = set()          # (MaNV, ngày, giờ) đã có lịch
        sales: dict[tuple[int, str], dict[date, int]] = defaultdict(lambda: defaultdict(int))
        peak_w = {h: (4.0 if 17 <= h <= 19 else 2.5 if 6 <= h <= 8 else 1.0) for h in range(24)}
        main_weights = {"GYM": 60, "YOGA": 25, "GROUPX": 15}

        for i in range(1, members + 1):
            num = member_offset + i
            mahv = f"{P}-HV-{num:08d}"
            female = rng.random() < 0.52
            gt = "Nữ" if female else ("Khác" if rng.random() < 0.02 else "Nam")
            if rng.random() < 0.3:
                reg = start - timedelta(days=rng.randrange(1, 365))
            else:
                reg = start + timedelta(days=rng.randrange(0, total_days - 1))
            birthday = reg - timedelta(days=rng.randrange(16 * 365, 60 * 365))
            status = rng.choices(("Đang hoạt động", "Tạm khóa", "Ngừng hoạt động"), weights=(93, 5, 2))[0]
            emit("HOIVIEN", MaHV=mahv, HoTen=make_name(female), CCCD=f"079{num:09d}", SDT=f"09{num:08d}",
                 Email=f"hv{num:08d}@fitlife.test" if rng.random() < 0.92 else "", GioiTinh=gt,
                 NgaySinh=d_iso(birthday), NgayDangKy=d_iso(reg), TrangThai=status)

            home = rng.randrange(len(branch_ids))
            mains = [s for s in ("GYM", "YOGA", "GROUPX") if s in branch_svcs[home]]
            main_svc = rng.choices(mains, weights=[main_weights[s] for s in mains])[0]
            is_pt = rng.random() < 0.15
            rate = visits_per_week * rng.uniform(0.4, 1.6)
            first = max(reg, start)
            span = (end - first).days
            n_inv = max(1, invoices_per_member + rng.randint(-2, 2))
            inv_days = sorted(first + timedelta(days=rng.randrange(span)) for _ in range(n_inv))
            active_until: dict[str, date] = {}
            visit_days: set[int] = set()
            pt_days: set[int] = set()
            payments: list[tuple[datetime, int]] = []

            for k, d in enumerate(inv_days):
                mahd = next_id("HD", 12)
                created = datetime.combine(d, time(rng.randrange(8, 21), rng.randrange(60), rng.randrange(60)))
                manv = rng.choice(staff_at(home, d, SELLERS))
                if (end - d).days <= 2:
                    inv_status = rng.choices(("Đã thanh toán", "Chờ thanh toán"), weights=(70, 30))[0]
                else:
                    inv_status = rng.choices(("Đã thanh toán", "Đã hủy"), weights=(94, 6))[0]
                paid = inv_status == "Đã thanh toán"

                if k == 0:
                    kind = main_svc
                elif is_pt and rng.random() < 0.3:
                    kind = "PT"
                else:
                    kind = rng.choices((main_svc, "SPA", None), weights=(45, 5, 50))[0]
                lines: list[tuple[int, int, int, str, str]] = []   # (STT, SoLuong, DonGia, MaGoi, MaSP)
                pkg = None
                if kind:
                    pkg = rng.choice(pk_by_svc[kind])
                    lines.append((1, 1, pkg[4], pkg[0], ""))
                if not kind or rng.random() < 0.25:
                    for _ in range(rng.choices((1, 2, 3), weights=(60, 30, 10))[0]):
                        sp, gia = rng.choice(products)
                        if all(l[4] != sp for l in lines):
                            lines.append((len(lines) + 1, rng.choices((1, 2, 3), weights=(75, 20, 5))[0], gia, "", sp))
                subtotal = sum(sl * dg for _, sl, dg, _, _ in lines)
                discount = 0
                if rng.random() < 0.1 and subtotal >= 200000:
                    discount = int(subtotal * rng.choice((0.05, 0.1)) // 1000 * 1000)
                total = subtotal - discount
                for stt, sl, dg, mg, sp in lines:
                    emit("CT_HOADON", MaHD=mahd, STT=stt, SoLuong=sl, DonGia=dg, MaGoi=mg, MaSP=sp)
                emit("HOADON", MaHD=mahd, NgayLap=d_iso(d), GiamGia=discount, TongTien=total, TrangThai=inv_status, MaHV=mahv, MaNV=manv)

                pay_time = created + timedelta(minutes=rng.randrange(1, 15))
                if paid or (inv_status == "Đã hủy" and rng.random() < 0.5):
                    hinh = rng.choices(("Tiền mặt", "VNPay", "Thẻ"), weights=(40, 35, 25))[0]
                    if paid and hinh != "Tiền mặt" and rng.random() < 0.05:
                        emit("THANHTOAN", MaTT=next_id("TT", 12), HinhThuc=hinh, MaGiaoDich=f"TXN{rng.randrange(10**11, 10**12)}",
                             SoTien=total, ThoiDiem=dt_iso(pay_time - timedelta(minutes=1)), KetQua="Thất bại", MaHD=mahd)
                    emit("THANHTOAN", MaTT=next_id("TT", 12), HinhThuc=hinh,
                         MaGiaoDich=f"TXN{rng.randrange(10**11, 10**12)}" if hinh != "Tiền mặt" else "",
                         SoTien=total, ThoiDiem=dt_iso(pay_time), KetQua="Thành công" if paid else "Thất bại", MaHD=mahd)
                if not paid:
                    continue
                payments.append((pay_time, total))

                for stt, sl, dg, mg, sp in lines:
                    if sp:
                        sales[(home, sp)][month_start(d)] += sl
                        emit("NHATKY_TONKHO", MaNK=next_id("NK", 12), LoaiThayDoi="Xuất kho", SLThayDoi=-sl,
                             ThoiDiem=dt_iso(pay_time), LyDo=f"Bán theo hóa đơn {mahd}", MaCN=branch_ids[home],
                             MaSP=sp, MaHD=mahd, MaNV=manv)

                # Hoàn tiền một phần cho dòng sản phẩm (khoảng 1,5% hóa đơn có sản phẩm)
                sp_lines = [l for l in lines if l[4]]
                if sp_lines and rng.random() < 0.015:
                    yc = pay_time + timedelta(days=rng.randrange(1, 7), hours=rng.randrange(1, 8))
                    if yc.date() < end:
                        line = rng.choice(sp_lines)
                        slh = rng.randint(1, line[1])
                        tien = slh * line[2]
                        recent = (end - yc.date()).days < 5
                        tt = "Chờ duyệt" if recent and rng.random() < 0.6 else rng.choices(("Đã duyệt", "Từ chối"), weights=(80, 20))[0]
                        ql = staff_at(home, yc.date(), ("Quản lý chi nhánh",)) or [manv]
                        duyet = yc + timedelta(hours=rng.randrange(2, 24)) if tt != "Chờ duyệt" else None
                        mapht = next_id("HT", 12)
                        emit("HOANTIEN", MaPhieuHoan=mapht, ThoiDiemYC=dt_iso(yc),
                             LyDo=rng.choice(("Sản phẩm lỗi", "Đổi ý trong 7 ngày", "Giao nhầm sản phẩm")),
                             SoTienHoan=tien, TrangThaiDuyet=tt, ThoiDiemDuyet=dt_iso(duyet) if duyet else "", MaHD=mahd,
                             MaNVThucHien=manv, MaNVPheDuyet=ql[0] if duyet else "")
                        emit("CT_HOANTIEN", MaPhieuHoan=mapht, STT=line[0], SoLuongHoan=slh, SoTienHoan=tien)
                        if tt == "Đã duyệt":
                            deferred["HOADON"][-1]["TrangThai"] = "Hoàn một phần"
                            sales[(home, line[4])][month_start(duyet.date())] -= slh
                            emit("NHATKY_TONKHO", MaNK=next_id("NK", 12), LoaiThayDoi="Nhập trả", SLThayDoi=slh,
                                 ThoiDiem=dt_iso(duyet), LyDo=f"Hoàn trả theo phiếu {mapht}", MaCN=branch_ids[home],
                                 MaSP=line[4], MaHD=mahd, MaNV=ql[0])

                if not pkg:
                    continue
                ma_goi, svc, thoihan, sobuoi, _ = pkg
                bd = max(d, active_until.get(svc, d))       # gói mới nối tiếp gói cùng dịch vụ còn hạn
                kt = bd + timedelta(days=thoihan)            # ngày hết hạn (không tính ngày này)
                active_until[svc] = kt
                madk = next_id("DK", 12)
                days = (min(kt, end) - bd).days              # số ngày đã dùng, tới hết hôm qua

                # ----- Check-in -----
                if svc != "PT" and days > 0:
                    n_visit = int(days / 7 * (rate if svc != "SPA" else 0.4))
                    for off in rng.sample(range(days), min(n_visit, days)):
                        day = bd + timedelta(days=off)
                        o = day.toordinal()
                        if o in visit_days:
                            continue
                        visit_days.add(o)
                        bi = home if (svc in branch_svcs[home] and rng.random() < 0.85) else rng.choice(branches_with[svc])
                        mo, dong = open_close[bi]
                        hours = list(range(mo.hour + (1 if mo.minute else 0), dong.hour))
                        h = rng.choices(hours, weights=[peak_w[x] for x in hours])[0]
                        vao = datetime.combine(day, time(h, rng.randrange(60), rng.randrange(60)))
                        close_dt = datetime.combine(day, dong)
                        if vao > close_dt - timedelta(minutes=30):
                            vao = close_dt - timedelta(minutes=rng.randrange(30, 90))
                        auto = rng.random() < 0.04
                        ra = close_dt if auto else min(vao + timedelta(minutes=rng.randrange(40, 121)), close_dt)
                        maci = next_id("CI", 12)
                        emit("CHECKIN", MaCheckIn=maci, TGVao=dt_iso(vao), TGRa=dt_iso(ra), TuDongDong=int(auto),
                             MaDK=madk, MaTB=rng.choice(checkin_devices[bi]))
                        if auto and rng.random() < 0.3 and day + timedelta(days=1) < end:
                            lt = staff_at(bi, day + timedelta(days=1), ("Lễ tân",)) or staff_at(bi, day, SELLERS)
                            if lt:
                                emit("DIEUCHINH_CHECKIN", MaCheckIn=maci,
                                     ThoiDiemDC=dt_iso(datetime.combine(day + timedelta(days=1), time(9, rng.randrange(60)))),
                                     LyDoDC="Hội viên quên check-out, chỉnh giờ ra theo camera", MaNV=lt[0])

                # ----- Lịch PT -----
                used = 0
                if sobuoi:
                    if kt <= end:
                        target = int(sobuoi * rng.uniform(0.75, 1.0))
                    else:
                        target = int(sobuoi * max(0, days) / thoihan * rng.uniform(0.8, 1.0))
                    target = min(target, sobuoi, max(days, 0))
                    offs = sorted(rng.sample(range(days), min(days, int(target * 1.15) + 2))) if days > 0 else []
                    mo, dong = open_close[home]
                    slot_hours = list(range(mo.hour + 1, dong.hour - 1))
                    pref = [None]

                    def book(day: date, state: str) -> bool:
                        o = day.toordinal()
                        if o in pt_days:
                            return False
                        candidates = staff_at(home, day, ("Huấn luyện viên",))
                        if not candidates:
                            return False
                        if pref[0] not in candidates:      # HLV cũ đã chuyển chi nhánh: đổi HLV khác của chi nhánh
                            pref[0] = rng.choice(candidates)
                        for attempt in range(6):
                            nv = pref[0] if attempt < 3 else rng.choice(candidates)
                            h = rng.choices(slot_hours, weights=[peak_w[x] for x in slot_hours])[0]
                            if (nv, o, h) in hlv_busy:
                                continue
                            hlv_busy.add((nv, o, h))
                            pt_days.add(o)
                            tbd = datetime.combine(day, time(h, 0))
                            huy = state == "Đã hủy"
                            emit("LICHHEN_PT", MaLH=next_id("LH", 12), TGBatDau=dt_iso(tbd), TGKetThuc=dt_iso(tbd + timedelta(hours=1)),
                                 TrangThai=state, LyDoHuy=rng.choice(CANCEL_REASONS) if huy else "",
                                 TGHuy=dt_iso(tbd - timedelta(hours=rng.randrange(5, 48))) if huy else "",
                                 DiemDanhGia=rng.choices((3, 4, 5), weights=(15, 40, 45))[0]
                                 if state == "Đã hoàn thành" and rng.random() < 0.75 else "",
                                 MaDK=madk, MaCN=branch_ids[home], MaNV=nv)
                            return True
                        return False

                    for off in offs:
                        if used >= target:
                            break
                        day = bd + timedelta(days=off)
                        if rng.random() < 0.08:
                            book(day, "Đã hủy")       # hủy trước >= 4 giờ: không trừ buổi
                            continue
                        if book(day, "Đã hoàn thành"):
                            used += 1
                    if kt > end + timedelta(days=1) and used < sobuoi:   # lịch sắp tới của gói còn hạn
                        for off in sorted(rng.sample(range(1, 11), rng.randint(1, 2))):
                            day = end + timedelta(days=off)
                            if day < kt and used < sobuoi and book(day, "Đã đặt"):
                                used += 1

                st = "Hết hạn" if kt <= end else ("Tạm ngưng" if rng.random() < 0.01 else "Đang hoạt động")
                emit("GOI_DANGKY", MaDK=madk, NgayBatDau=d_iso(bd), SoBuoiPT=sobuoi, SoBuoiConLai=sobuoi - used,
                     TrangThai=st, MaHD=mahd, STT=1)

            # ----- Chi tiêu theo kỳ, điểm, hạng: tính từ hóa đơn đã thanh toán -----
            by_month: dict[date, int] = defaultdict(int)
            points = 0
            for t, amt in payments:
                by_month[month_start(t.date())] += amt
                points += amt // 100000
            for ky in sorted(by_month):
                emit("CHITIEU_KY", MaHV=mahv, Ky=d_iso(ky), SoTien=by_month[ky])

            def total12(at: date) -> int:
                lo = add_months(month_start(at), -11)
                return sum(v for ky, v in by_month.items() if lo <= ky <= at)

            # Xét hạng khi thanh toán và đầu mỗi tháng (job trừ chi tiêu quá 12 tháng)
            events: list[tuple[datetime, date]] = [(t, t.date()) for t, _ in payments]
            if payments:
                m = add_months(month_start(payments[0][0].date()), 1)
                while m <= end:
                    events.append((datetime.combine(m, time(0, 0, 1)), m))
                    m = add_months(m, 1)
            events.sort()
            reg_dt = datetime.combine(reg, time(8, 0))
            cur = tier_ids[0]
            emit("LICHSU_HANG", MaHV=mahv, ThoiDiem=dt_iso(reg_dt), HangCu="", HangMoi=cur)
            seen = {reg_dt}
            last_eval = reg_dt
            for t, at in events:
                new = tier_of(total12(at))
                last_eval = t
                if new != cur and t not in seen:
                    emit("LICHSU_HANG", MaHV=mahv, ThoiDiem=dt_iso(t), HangCu=cur, HangMoi=new)
                    seen.add(t)
                    cur = new
            emit("LOYALTY", MaHV=mahv, DiemThuong=points, TongChiTieu12T=total12(end),
                 NgayCapNhat=dt_iso(last_eval), MaHang=cur)

        # ---------------- Tồn kho: nhập đầu kỳ + nhập bổ sung đầu mỗi tháng ----------------
        for bi, b in enumerate(branch_ids):
            for sp, _ in products:
                nguong = rng.randrange(5, 21)
                ton = 0
                m = month_start(start)
                first_month = True
                while m <= end:
                    need = sales[(bi, sp)].get(m, 0)
                    nhap = max(0, need + nguong - ton) + (rng.randrange(20, 60) if first_month else rng.randrange(0, 15))
                    if nhap > 0:
                        manv = (staff_at(bi, m, ("Nhân viên bán hàng", "Quản lý chi nhánh")) or staff_of_branch[bi])[0]
                        emit("NHATKY_TONKHO", MaNK=next_id("NK", 12), LoaiThayDoi="Nhập kho", SLThayDoi=nhap,
                             ThoiDiem=dt_iso(datetime.combine(m, time(7, 30))),
                             LyDo="Nhập tồn đầu kỳ" if first_month else "Nhập hàng bổ sung đầu tháng",
                             MaCN=b, MaSP=sp, MaHD="", MaNV=manv)
                    ton += nhap - need
                    first_month = False
                    m = add_months(m, 1)
                emit("TONKHO", MaCN=b, MaSP=sp, SoLuongTon=ton, NguongToiThieu=nguong)

    for table, rows in deferred.items():
        with (output / f"{table}.csv").open("w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=TABLE_COLUMNS[table])
            w.writeheader()
            w.writerows(rows)
    return counts


# ============================ NẠP VÀO SQL SERVER ============================

def _converter(data_type: str):
    if data_type in ("int", "bigint", "smallint", "tinyint", "bit"):
        return int
    if data_type in ("decimal", "numeric", "money"):
        return Decimal
    if data_type == "date":
        return date.fromisoformat
    if data_type in ("datetime2", "datetime", "smalldatetime"):
        return lambda s: datetime.strptime(s, "%Y-%m-%d %H:%M:%S")
    if data_type == "time":
        return lambda s: datetime.strptime(s if s.count(":") == 2 else s + ":00", "%H:%M:%S").time()
    return str


def load_csvs(output: Path, connection_string: str, batch_size: int) -> None:
    try:
        import pyodbc
    except ImportError as exc:
        raise RuntimeError("Cần pyodbc để nạp dữ liệu: python -m pip install pyodbc") from exc

    conn = pyodbc.connect(connection_string, autocommit=False)
    db = conn.execute("SELECT DB_NAME()").fetchval()
    print(f"== Nạp vào CSDL {db}")
    try:
        cur = conn.cursor()
        existing = cur.execute("SELECT COUNT(*) FROM dbo.HOIVIEN").fetchval()
        if existing:
            raise RuntimeError(f"CSDL {db} đã có {existing:,} hội viên. Chạy 3_Reset.sql (hoặc tạo lại CSDL) rồi nạp lại.")
        cur.fast_executemany = True
        for table in LOAD_ORDER:
            columns = TABLE_COLUMNS[table]
            meta = {r[0]: r for r in cur.execute(
                "SELECT COLUMN_NAME, DATA_TYPE, CHARACTER_MAXIMUM_LENGTH, NUMERIC_PRECISION, NUMERIC_SCALE "
                "FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = 'dbo' AND TABLE_NAME = ?", table).fetchall()}
            convs = [_converter(meta[c][1]) for c in columns]
            sizes = []
            for c in columns:
                _, typ, clen, prec, scale = meta[c]
                if typ in ("nvarchar", "nchar"):
                    sizes.append((pyodbc.SQL_WVARCHAR, clen, 0))
                elif typ in ("varchar", "char"):
                    sizes.append((pyodbc.SQL_VARCHAR, clen, 0))
                elif typ in ("decimal", "numeric"):
                    sizes.append((pyodbc.SQL_DECIMAL, prec, scale))
                elif typ in ("int", "smallint", "tinyint", "bit"):
                    sizes.append((pyodbc.SQL_INTEGER, 0, 0))
                elif typ == "bigint":
                    sizes.append((pyodbc.SQL_BIGINT, 0, 0))
                elif typ == "date":
                    sizes.append((pyodbc.SQL_TYPE_DATE, 0, 0))
                elif typ in ("datetime2", "datetime"):
                    sizes.append((pyodbc.SQL_TYPE_TIMESTAMP, 19, 0))
                elif typ == "time":
                    sizes.append((pyodbc.SQL_SS_TIME2, 8, 0))
                else:
                    sizes.append(None)
            sql = (f"INSERT INTO dbo.[{table}] ({', '.join(f'[{c}]' for c in columns)}) "
                   f"VALUES ({', '.join('?' for _ in columns)})")
            t0 = clock.perf_counter()
            n = 0
            with (output / f"{table}.csv").open("r", encoding="utf-8", newline="") as f:
                reader = csv.reader(f)
                next(reader)
                rows: list[tuple] = []
                for row in reader:
                    rows.append(tuple(conv(v) if v != "" else None for conv, v in zip(convs, row)))
                    if len(rows) >= batch_size:
                        cur.setinputsizes(sizes)
                        cur.executemany(sql, rows)
                        n += len(rows)
                        rows.clear()
                if rows:
                    cur.setinputsizes(sizes)
                    cur.executemany(sql, rows)
                    n += len(rows)
            conn.commit()
            print(f"   {table:<18} {n:>10,} dòng  {clock.perf_counter() - t0:6.1f}s")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Sinh dữ liệu mẫu FitLife Hub (CSV) và nạp vào SQL Server.")
    p.add_argument("--members", type=int, default=70000, help="Số hội viên (mặc định 70000).")
    p.add_argument("--invoices-per-member", type=int, default=5, help="Số hóa đơn trung bình mỗi hội viên (mặc định 5).")
    p.add_argument("--visits-per-week", type=float, default=0.35,
                   help="Số lượt check-in trung bình mỗi tuần của một gói (mặc định 0.35, khoảng 1 triệu lượt).")
    p.add_argument("--end-date", type=date.fromisoformat, default=None, help="Ngày kết thúc dữ liệu YYYY-MM-DD (mặc định: hôm nay).")
    p.add_argument("--months", type=int, default=24, help="Số tháng dữ liệu tính lùi từ --end-date (mặc định 24).")
    p.add_argument("--id-prefix", default="GEN", help="Tiền tố mã, 1-3 ký tự (mặc định GEN).")
    p.add_argument("--member-offset", type=int, default=0, help="Bắt đầu đánh số hội viên sau giá trị này.")
    p.add_argument("--seed", type=int, default=20261206, help="Seed ngẫu nhiên để sinh lặp lại được.")
    p.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "generated_data", help="Thư mục CSV.")
    p.add_argument("--load", action="store_true", help="Nạp CSV vào SQL Server sau khi sinh.")
    p.add_argument("--no-generate", action="store_true", help="Không sinh lại, chỉ nạp CSV đã có trong --output.")
    p.add_argument("--connection-string", action="append", default=[],
                   help="Chuỗi kết nối ODBC; lặp lại để nạp cùng dữ liệu vào nhiều CSDL.")
    p.add_argument("--batch-size", type=int, default=5000, help="Số dòng mỗi lô (mặc định 5000).")
    a = p.parse_args()
    if a.members < 1:
        p.error("--members phải >= 1")
    if not a.id_prefix.isascii() or not a.id_prefix.isalnum() or len(a.id_prefix) > 3:
        p.error("--id-prefix gồm 1-3 chữ cái/chữ số ASCII")
    a.id_prefix = a.id_prefix.upper()
    if a.member_offset < 0 or a.member_offset + a.members > 99_999_999:
        p.error("--member-offset + --members không vượt quá 99.999.999")
    if a.months < 6:
        p.error("--months phải >= 6")
    if a.load and not a.connection_string:
        p.error("--load cần ít nhất một --connection-string")
    return a


def main() -> int:
    a = parse_args()
    if not a.no_generate:
        t0 = clock.perf_counter()
        counts = generate_data(a.output, a.members, a.invoices_per_member, a.seed, a.id_prefix, a.member_offset,
                               a.end_date, a.months, a.visits_per_week)
        print(f"Đã sinh CSV vào {a.output.resolve()} trong {clock.perf_counter() - t0:.0f}s "
              f"(seed {a.seed}, dữ liệu đến {a.end_date or date.today()})")
        for table, n in counts.items():
            print(f"   {table:<18} {n:>10,}")
    if a.load:
        for cs in a.connection_string:
            load_csvs(a.output, cs, a.batch_size)
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    try:
        raise SystemExit(main())
    except RuntimeError as error:
        print(f"Lỗi: {error}", file=sys.stderr)
        raise SystemExit(1) from error
