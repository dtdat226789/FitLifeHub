# Thiết kế vật lý FitLife Hub (giai đoạn 2): giải pháp cho 5 vấn đề và kết quả đo

Tài liệu này dùng làm khung cho phần **mức vật lý** của báo cáo. Mỗi vấn đề có: nguyên nhân trên bản chưa tối ưu,
giải pháp đã cài trên `FitLifeHub`, file chứa giải pháp, kết quả đo và cách chụp minh chứng.

**Môi trường đo:** SQL Server 2022 Developer, máy 4 nhân CPU, 16 GB RAM, ngày 20/12/2026.
**Dữ liệu:** `GenerateSampleData.py` bản 2, seed 20261206: 12 chi nhánh, 144 nhân viên (96 HLV), 70.040 hội viên,
349.839 hóa đơn, 491.064 dòng hóa đơn, 203.211 gói đăng ký, 866.719 lượt check-in, 159.043 lịch PT, 270.729 dòng CHITIEU_KY,
264.254 dòng nhật ký tồn kho. Cả hai CSDL có cùng dữ liệu.
**Công cụ đo:** `benchmark/DoHieuNang.py` (thời gian phía client + logical reads của phiên) và `benchmark/SoSanh_SSMS.sql`
(STATISTICS IO/TIME + execution plan để chụp).

## Tổng quan: hai CSDL, cùng lược đồ logic

| | `FitLifeHub_Original` (trước) | `FitLifeHub` (sau) |
|---|---|---|
| Bảng | 25 bảng của nhóm | 25 bảng của nhóm + 4 bảng tổng hợp/trạng thái |
| Chỉ mục | Chỉ PK, UNIQUE (CCCD, SĐT, Email) | + 21 chỉ mục phụ (`5_Index.sql`), trong đó 4 filtered index và 2 unique index nghiệp vụ |
| Partition | Không | `CHECKIN` phân vùng theo tháng của `TGVao` (`database/partition/1_CreatePartition.sql` của nhóm + `4_Partition.sql`) |
| Function | Không | 5 hàm (`6_Function.sql`) |
| Trigger | Không | 4 trigger (`8_Trigger.sql`) |
| Job | Không | Tổng hợp hằng đêm, chốt kỳ loyalty, thêm partition (`7_BangTongHop_Job.sql`) |
| Procedure | Cùng tên, cùng tham số, viết “ngây thơ” (`app/db-nhom/02`) | Cùng tên, cùng tham số, dùng các cấu trúc trên (`app/db-nhom/03`) |

Hai bản dùng chung `app/db-nhom/01_app_chung.sql` cho các chức năng tần suất thấp, nên chênh lệch ở các chức năng này chỉ do chỉ mục.

## Bảng kết quả tổng hợp

| Vấn đề | Chức năng | Trước: TB ms | Trước: logical reads | Sau: TB ms | Sau: logical reads | Nhanh hơn |
|---|---|---|---|---|---|---|
| VĐ1 | Check-in: xác thực gói + ghi lượt (`sp_CheckIn`) | 79,1 | 16.227 | 0,8 | 101 | 102 lần |
| VĐ1 | Tra cứu lịch sử tập 6 tháng (`sp_HoiVien_LichSu`) | 162,7 | 18.846 | 1,1 | 169 | 142 lần |
| VĐ4 | Thanh toán + tích điểm + xét hạng (`sp_ThanhToanHoaDon`) | 100,6 | 12.072 | 1,2 | 150 | 87 lần |
| VĐ3 | Doanh thu 12 tháng theo tháng, mọi chi nhánh | 248,2 | 14.473 | 13,0 | 68 | 19 lần |
| VĐ3 | Tỷ lệ lấp đầy theo giờ, 1 chi nhánh, 1 ngày | 1.543,6 | 163.305 | 0,8 | 141 | khoảng 2.000 lần |
| VĐ5 | Hoa hồng HLV tháng trước (`sp_TinhHoaHong`) | 39,4 | 32.419 | 0,9 | 400 | 45 lần |

| Tải đồng thời | Trước | Sau |
|---|---|---|
| VĐ1: 10 luồng x 20 lượt check-in | TB 488 ms, P95 718 ms | TB 3,5 ms, P95 6,7 ms (yêu cầu < 50 ms) |
| VĐ2: 20 yêu cầu đặt cùng HLV, cùng giờ, cùng lúc | 20/20 thành công → **20 lịch trùng** | 1/20 thành công, 19 bị từ chối (lỗi 50205) |

Kết quả báo cáo của hai bản **giống hệt nhau** (doanh thu, lấp đầy, tổng số buổi và tổng hoa hồng), trừ hoa hồng theo chi nhánh
của HLV điều chuyển, nơi bản trước **sai** (xem vấn đề 5).

---

## Vấn đề 1. Nghẽn check-in giờ cao điểm

**Truy vấn nóng:** quét thẻ → kiểm tra hội viên còn hoạt động, thiết bị hợp lệ, trong giờ mở cửa, có gói còn hạn dùng được tại chi nhánh,
không có lượt đang mở → ghi lượt check-in. Tần suất: hơn 10.000 lượt/giờ lúc 17h–20h.

**Trước:** lược đồ không lưu `MaHV` trong `CHECKIN`/`GOI_DANGKY` và không lưu ngày hết hạn, nên phải đi
`HOADON → GOI_DANGKY → CT_HOADON → GOIDICHVU` rồi `CHECKIN`. Không có chỉ mục theo `HOADON.MaHV`, `GOI_DANGKY.MaHD`, `CHECKIN.MaDK`
nên mỗi lượt quét **Clustered Index Scan** các bảng này (khoảng 16.000 logical reads). Hai lần quét thẻ cùng lúc có thể tạo hai lượt mở.

**Sau:**
- `IX_HD_MaHV (MaHV) INCLUDE (NgayLap, TongTien, TrangThai)`, `IX_GOIDK_HD (MaHD, STT) INCLUDE (...)`: mỗi bước là Index Seek trên vài dòng.
- Filtered index `IX_CI_DangMo (MaDK) INCLUDE (TGVao) WHERE TGRa IS NULL`: chỉ chứa lượt chưa check-out (vài trăm dòng thay vì gần 1 triệu).
- Partition `CHECKIN` theo tháng: lượt mới luôn ghi vào cuối partition tháng hiện tại; truy vấn có `TGVao >= hôm nay` chỉ chạm 1 partition.
- `sp_getapplock` theo hội viên trong `sp_CheckIn`: hai lần quét thẻ đồng thời của một người chạy nối tiếp, không tạo hai lượt mở.
- `fn_GoiHieuLuc(@MaHV, @Ngay)`: hàm inline trả các gói còn hiệu lực, dùng lại ở nhiều nơi.

**Kết quả:** 79 ms → 0,8 ms một lượt (16.227 → 101 logical reads); 10 luồng đồng thời P95 718 ms → 6,7 ms, đạt yêu cầu < 50 ms.

**Chụp minh chứng:** khối 1 của `SoSanh_SSMS.sql` (plan bản trước có Clustered Index Scan trên HOADON/GOI_DANGKY, bản sau toàn Index Seek);
trang “Demo hiệu năng” của app, nút Check-in.

**Phương án đã cân nhắc:** thêm cột `MaHV`, `NgayHetHan` vào `GOI_DANGKY` (phi chuẩn hóa) sẽ bỏ được 2 phép nối. Nhóm chọn giữ lược đồ
logic của giai đoạn 1 vì chỉ mục đã đưa thời gian xuống dưới 1 ms; có thể nêu trong báo cáo như hướng mở rộng.

## Vấn đề 2. Xung đột đặt lịch HLV (overbooking)

**Trước:** `sp_DatLichPT` kiểm tra “HLV còn trống?” rồi mới INSERT, không khóa. 20 giao dịch đồng thời cùng thấy “còn trống” và cùng ghi:
20/20 thành công, HLV có 20 lịch cùng giờ. `SoBuoiConLai` cũng bị ghi đè (lost update).

**Sau:** ba lớp bảo vệ, lớp sau là chốt chặn của lớp trước:
1. **Procedure:** `sp_DatLichPT` khóa gói (`UPDLOCK, HOLDLOCK`), lấy `sp_getapplock` theo HLV rồi theo hội viên (luôn cùng thứ tự để tránh deadlock),
   kiểm tra giao nhau **bên trong** khóa, rồi mới ghi và trừ buổi.
2. **Trigger** `trg_LICHHEN_PT_KhongTrungLich`: lấy cùng khóa ứng dụng theo HLV và từ chối mọi lịch giao nhau (kể cả giao nhau một phần,
   kể cả khi INSERT thẳng không qua procedure), đồng thời kiểm tra HLV đúng chi nhánh vào ngày tập.
3. **Unique filtered index** `UX_LH_HLV_KhungGio (MaNV, TGBatDau) WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')`.
   Tạo được vì dữ liệu mẫu bản 2 không còn lịch trùng (bản 1 có 23.671 cặp trùng).
- `IX_LH_HLV_TG (MaNV, TGBatDau)` giúp phép kiểm tra giao nhau là Index Seek.

**Kết quả:** 20 yêu cầu đồng thời → 1 thành công, 19 nhận lỗi 50205 “Khung giờ này HLV đã có người đặt.”

**Chụp minh chứng:** trang “Demo hiệu năng” → Đặt trùng lịch; khối 6 của `SoSanh_SSMS.sql` (INSERT thẳng bị trigger chặn).

## Vấn đề 3. Bùng nổ dữ liệu log và báo cáo chậm

**Trước:** báo cáo doanh thu quét toàn bộ `HOADON`, tính lại tổng từ `CT_HOADON` và suy chi nhánh của từng hóa đơn qua `LICHSU_CONGTAC`
(14.473 reads). Báo cáo lấp đầy theo giờ quét cả bảng `CHECKIN` cho mỗi khung giờ (163.305 reads, 1,5 giây cho **một** chi nhánh, **một** ngày).

**Sau:**
- **Partition** `CHECKIN` theo tháng: thiết kế, phân tích và số đo riêng ở `database/partition/` (`0_Analysis_Design.md`,
  `PF_CheckIn_Monthly` / `PS_CheckIn_Monthly`, 36 mốc 2024-01 → 2026-12, RANGE RIGHT). Clustered index chuyển sang `(TGVao, MaCheckIn)`
  trên partition scheme; `PK_CHECKIN (MaCheckIn)` vẫn là khóa chính nhưng nonclustered.
  `4_Partition.sql` bổ sung `sp_Partition_ThemThang` (job hằng đêm luôn tách sẵn partition rỗng cho tháng kế tiếp, xử lý nhược điểm
  "phải SPLIT định kỳ sau 2026") và `vw_CheckIn_Partition` để xem số dòng từng partition.
- **Bảng tổng hợp** (`7_BangTongHop_Job.sql`), mỗi bảng chọn cách duy trì theo tần suất ghi của bảng gốc:

| Bảng | Hạt | Duy trì | Lý do |
|---|---|---|---|
| `TH_DOANHTHU_NGAY` | ngày x chi nhánh | Trigger `trg_HOADON_TongHopDoanhThu`, tức thời | Thanh toán vài nghìn lần/ngày, trigger chỉ cộng phần chênh lệch |
| `TH_LUOTVAO_GIO` | chi nhánh x ngày x giờ (số vào, số ra) | Job hằng đêm `sp_TongHop_LuotVao_HangDem`; hôm nay tính trực tiếp | Check-in 10.000 lượt/giờ: trigger sẽ tranh chấp khóa trên cùng dòng tổng hợp, làm chậm lại vấn đề 1 |
| `TH_BUOIDAY_THANG` | tháng x HLV x chi nhánh | Trigger `trg_LICHHEN_PT_TongHopHoaHong` | Chỉ đổi khi buổi tập hoàn thành (xem vấn đề 5) |

- Số người có mặt trong khung giờ `[h, h+1)` = lũy kế lượt vào trước `h+1` trừ lũy kế lượt ra trước hoặc đúng `h`, nên chỉ cần lưu
  số vào/số ra theo giờ, không lưu từng lượt.
- Chỉ mục phụ: `IX_HD_NgayLap`, `IX_CI_TB_TG`, `IX_CTHD_MaGoi`, `IX_CTHD_MaSP` cho các báo cáo còn tính trực tiếp.

**Kết quả:** doanh thu 12 tháng 248 ms → 13 ms; lấp đầy theo giờ 1.544 ms → 0,8 ms. Kết quả hai bản giống nhau từng dòng.

**Chụp minh chứng:** khối 2, 3 của `SoSanh_SSMS.sql`; trong plan của báo cáo trên ngày hôm nay, thuộc tính **Actual Partition Count = 1**.

## Vấn đề 4. Tính lại hạng hội viên quá tải

**Trước:** mỗi lần thanh toán, `sp_ThanhToanHoaDon` cộng lại toàn bộ hóa đơn đã thanh toán của hội viên trong 12 tháng (quét `HOADON`)
để tính điểm và xét hạng: 12.072 reads, khoảng 100 ms mỗi hóa đơn.

**Sau:** lưu sẵn chi tiêu theo kỳ và cập nhật **cộng dồn**:
- Thanh toán chỉ cộng vào `CHITIEU_KY (MaHV, Ky)` của tháng hiện tại và `LOYALTY.TongChiTieu12T`, `DiemThuong`; hạng mới lấy từ
  `fn_HangTheoChiTieu` (vài dòng của bảng HANG). Không đọc lại hóa đơn cũ.
- Phần “trượt” của cửa sổ 12 tháng do job đầu tháng `sp_Loyalty_ChotKy`: trừ chi tiêu của đúng kỳ vừa ra khỏi cửa sổ
  (`IX_CTK_Ky` chỉ đọc các dòng của 1 kỳ), xét lại hạng và ghi `LICHSU_HANG` cho người bị đổi hạng.
- Ngưỡng hạng đã chốt (20/12/2026): Silver < 10 triệu ≤ Gold < 30 triệu ≤ Platinum, tính trên tổng chi tiêu 12 tháng.
  Lưu trong bảng HANG, sinh từ `TIERS` trong `GenerateSampleData.py`.

**Kết quả:** 100,6 ms → 1,2 ms mỗi lần thanh toán (12.072 → 150 reads).

**Chụp minh chứng:** khối 4 của `SoSanh_SSMS.sql`; trang “Demo hiệu năng” → Thanh toán.

## Vấn đề 5. Lịch sử điều chuyển và hoa hồng sai lệch

**Trước:** `sp_TinhHoaHong` lấy chi nhánh **hiện tại** của HLV (`LICHSU_CONGTAC` có `DenNgay IS NULL`). HLV chuyển từ A sang B giữa tháng
thì toàn bộ buổi dạy ở A bị tính cho B.

**Sau:**
- Lược đồ: `LICHSU_CONGTAC (MaNV, TuNgay, DenNgay, MaCN)`, mỗi dòng là nửa khoảng `[TuNgay, DenNgay)`; `LICHSU_LUONG` lưu mức hoa hồng theo ngày hiệu lực.
- Ràng buộc: trigger `trg_LICHSU_CONGTAC_KhongChongLan` (giai đoạn không chồng lấn, lỗi 50506) + unique filtered index
  `UX_LSCT_DangMo (MaNV) WHERE DenNgay IS NULL` (tối đa 1 giai đoạn đang mở). Nhờ vậy tại mỗi ngày nhân viên thuộc đúng 1 chi nhánh.
- `fn_ChiNhanhCuaNV(@MaNV, @Ngay)` và `fn_MucHoaHong(@MaNV, @Ngay)`: hàm inline tra chi nhánh và mức hoa hồng **tại ngày dạy**.
- `TH_BUOIDAY_THANG` + trigger `trg_LICHHEN_PT_TongHopHoaHong`: mỗi buổi chuyển sang “Đã hoàn thành” được ghi vào đúng (tháng, HLV, chi nhánh tại ngày dạy)
  với mức hoa hồng tại ngày đó; `sp_TinhHoaHong` chỉ đọc bảng này.
- `sp_NhanSu_DieuChuyen` đóng giai đoạn cũ và mở giai đoạn mới trong một giao dịch, trả về các lịch “Đã đặt” ở chi nhánh cũ cần xử lý.

**Kết quả (tháng 11/2026):** 3 HLV điều chuyển giữa tháng. Bản trước gán hết cho chi nhánh mới; bản sau tách đúng, ví dụ
`GEN-NV-0005`: trước 75 buổi ở Quận 3; sau 45 buổi ở Quận 1 + 30 buổi ở Quận 3. Tổng toàn hệ thống hai bản bằng nhau (14.556 buổi,
3.018.800.000 đ). Thời gian 39 ms → 0,9 ms.

**Chụp minh chứng:** khối 5 của `SoSanh_SSMS.sql` (kèm bảng LICHSU_CONGTAC của các HLV điều chuyển); trang “Demo hiệu năng” → Hoa hồng.

---

## Danh sách đối tượng đã tạo trên `FitLifeHub`

| File | Đối tượng |
|---|---|
| `database/partition/1_CreatePartition.sql` | `PF_CheckIn_Monthly`, `PS_CheckIn_Monthly`, `CIX_CHECKIN_TGVao`, `PK_CHECKIN` nonclustered |
| `4_Partition.sql` | `sp_Partition_ThemThang`, `vw_CheckIn_Partition` |
| `5_Index.sql` | `IX_HD_MaHV`, `IX_GOIDK_HD`, `IX_CI_DangMo`, `IX_CI_MaDK_TG`, `IX_CI_TB_TG`, `IX_TB_MaCN`, `IX_HD_NgayLap`, `IX_CTHD_MaGoi`, `IX_CTHD_MaSP`, `IX_LH_HLV_TG`, `IX_LH_MaDK`, `UX_LH_HLV_KhungGio`, `IX_LH_HoanThanh`, `IX_LSCT_CN`, `UX_LSCT_DangMo`, `IX_CTK_Ky`, `IX_LOY_MaHang`, `IX_HV_HoTen`, `IX_TT_MaHD`, `IX_NKTK_CN_SP_TG`, `IX_HT_MaHD` |
| `6_Function.sql` | `fn_ChiNhanhCuaNV`, `fn_MucHoaHong`, `fn_HangTheoChiTieu`, `fn_DiemThuong`, `fn_GoiHieuLuc` |
| `7_BangTongHop_Job.sql` | `TH_DOANHTHU_NGAY`, `TH_LUOTVAO_GIO`, `TH_BUOIDAY_THANG`, `TH_TRANGTHAI`; `sp_TongHop_DoanhThu_LamMoi`, `sp_TongHop_BuoiDay_LamMoi`, `sp_TongHop_LuotVao_HangDem`, `sp_Loyalty_ChotKy`, `sp_Job_HangDem` |
| `8_Trigger.sql` | `trg_HOADON_TongHopDoanhThu`, `trg_LICHHEN_PT_KhongTrungLich`, `trg_LICHHEN_PT_TongHopHoaHong`, `trg_LICHSU_CONGTAC_KhongChongLan` |
| `app/db-nhom/03_app_optimized.sql` | 7 procedure bản tối ưu: `sp_CheckIn`, `sp_CheckOut`, `sp_DatLichPT`, `sp_ThanhToanHoaDon`, `sp_BaoCao_DoanhThu`, `sp_BaoCao_LapDayTheoGio`, `sp_TinhHoaHong` (+ chỉ mục trùng tên với `5_Index.sql`, tự bỏ qua) |

## Chất lượng dữ liệu mẫu

`benchmark/KiemTraDuLieu.sql` kiểm tra 13 ràng buộc nghiệp vụ trên dữ liệu mẫu bản 2; tất cả đều 0 vi phạm: không lịch HLV giao nhau,
lịch PT đúng chi nhánh HLV tại ngày tập, không lịch “Đã đặt” trong quá khứ, số buổi PT khớp, check-in trong thời hạn gói, trong giờ mở cửa,
tại chi nhánh có dịch vụ, giai đoạn công tác không chồng lấn, CHITIEU_KY/LOYALTY/hạng khớp với hóa đơn, tồn kho khớp nhật ký, tổng tiền hóa đơn khớp chi tiết.
