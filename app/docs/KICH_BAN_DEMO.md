# Kịch bản demo ứng dụng FitLife Hub

Thời lượng dự kiến: 12–15 phút. Mỗi bước ghi rõ thao tác, procedure được gọi và kết quả mong đợi.
Số liệu trong ngoặc là kết quả đo ngày 20/12/2026 trên dữ liệu sinh bằng `GenerateSampleData.py` bản 2 (70.000 hội viên, 867.000 lượt check-in, 159.000 lịch PT, SQL Server 2022, máy 4 nhân CPU);
trên máy của nhóm con số sẽ khác nhưng chênh lệch giữa Original và bản tối ưu vẫn giữ.
Trong app, “Base” là `FitLifeHub_Original` và “Opt” là `FitLifeHub`.

## Chuẩn bị trước buổi demo

1. Chạy `CaiDat_TatCa.bat` ở thư mục gốc repo (xem `docs/HUONG_DAN_CAI_DAT_WINDOWS.md`). Dữ liệu mẫu tính đến ngày chạy,
   kèm 40 hội viên demo (mã `HV00000001`–`HV00000040`) có gói tập + gói PT còn hạn, nên chạy lại trong vòng vài tuần trước buổi demo.
2. `dotnet run --urls http://localhost:5080` trong `src/FitLifeHub.Web`, mở trình duyệt ở chế độ toàn màn hình.
3. Mở sẵn SQL Server Management Studio, kết nối cùng server, để chiếu execution plan khi được hỏi.
4. Chọn CSDL **FitLifeHub** ở góc phải thanh menu (huy hiệu màu xanh).

## Phần 1 – Kết nối và luồng nghiệp vụ (Opt)

### Bước 1. Trang chủ: kết nối SQL Server
- Mở `/`. Hai thẻ “Tối ưu (FitLifeHub)” và “Chưa tối ưu (FitLifeHub_Original)” đều báo **Kết nối thành công** kèm số chi nhánh.
- Chỉ vào bảng “Lệnh SQL” cuối trang: mỗi thẻ gọi `sp_DanhMuc_ChiNhanh` trên CSDL tương ứng.

### Bước 2. Đăng ký hội viên mới và lỗi dữ liệu đầu vào
- Hội viên → Thêm hội viên. Nhập CCCD 11 số, SĐT có chữ → bấm Lưu.
  **Mong đợi:** form báo “CCCD phải gồm đúng 12 chữ số”, “Số điện thoại phải gồm đúng 10 chữ số”, không gọi CSDL.
- Sửa CCCD thành CCCD của một hội viên có sẵn (lấy ở trang danh sách) → Lưu.
  **Mong đợi:** `sp_HoiVien_Them` trả lỗi 50017 “CCCD đã được đăng ký cho hội viên khác.” hiển thị ngay trên form.
- Nhập CCCD mới hợp lệ → Lưu. **Mong đợi:** chuyển sang trang chi tiết hội viên mới (mã `HV000000xx`).

### Bước 3. Bán gói tập và thanh toán (tích điểm, lên hạng)
- Bán hàng → Lập hóa đơn, chọn chi nhánh đầu tiên, nhập mã hội viên vừa tạo.
- Chọn gói “Gym 3 tháng” + gói “PT 1-1 12 buổi”, thêm 2 sản phẩm, giảm giá 100.000 → Tạo hóa đơn.
  **Mong đợi:** `sp_HoaDon_Tao` nhận danh sách dòng qua table-valued parameter, trả mã `HDxxxxxxxxxx`, trạng thái Chờ thanh toán.
- Thử lỗi: chọn VNPay nhưng để trống mã giao dịch → **50302** “Thanh toán VNPay/Thẻ phải có mã giao dịch.”
- Chọn Tiền mặt → Thanh toán.
  **Mong đợi:** `sp_ThanhToanHoaDon` trả Tổng tiền, Điểm cộng, Hạng cũ → Hạng mới theo bảng HANG (Silver < 10 triệu ≤ Gold < 30 triệu ≤ Platinum, tính trên chi tiêu 12 tháng).
  Mở lại hội viên: 2 gói đã kích hoạt, tồn kho sản phẩm giảm.
- (Tuỳ chọn) Lập hóa đơn có gói nhưng bỏ trống hội viên → **50308**; số lượng sản phẩm vượt tồn kho → **50303**.

### Bước 4. Check-in tại cửa
- Check-in → nhập mã hội viên vừa tạo, chọn một máy quét của chi nhánh đã bán gói → Check-in.
  **Mong đợi:** thông báo **MỞ CỬA**, gói dùng là Gym, ngày hết hạn.
- Bấm Check-in lần nữa → **50106** “Hội viên còn lượt check-in chưa check-out.”
- Nhập mã không tồn tại (`HV99999999`) → **50101**.
- Check-out → **Mong đợi:** số phút tập.

### Bước 5. Đặt lịch PT, hủy và hoàn buổi
- Lịch PT → nhập mã hội viên, chọn gói PT vừa mua, chi nhánh, ngày mai, một HLV của chi nhánh đó.
  Bảng bên phải là lịch HLV đó trong ngày (`sp_LichPT_LichHLV`).
- Chọn một giờ đã có người đặt → **50205** “Khung giờ này HLV đã có người đặt.”
- Chọn giờ trống → Đặt. **Mong đợi:** mã lịch mới, số buổi còn lại giảm 1.
- Bấm Hoàn thành cho lịch vừa đặt → **50214** “Buổi tập chưa diễn ra…”.
- Hủy với lý do → **Mong đợi:** “Đã hủy lịch … và hoàn lại 1 buổi.” (vì hủy trước 4 giờ); số buổi còn lại tăng lại.

### Bước 6. Báo cáo và nhân sự
- Báo cáo → Doanh thu, kiểu nhóm Quý: bảng doanh thu từng chi nhánh theo quý (`sp_BaoCao_DoanhThu`).
- Báo cáo → Tỷ lệ lấp đầy, chọn một ngày tuần trước: số người có mặt theo khung giờ (đông nhất 17h–20h).
- Nhân sự → Hoa hồng **tháng trước**: 3 HLV được điều chuyển giữa tháng đó nên có 2 dòng (chi nhánh cũ và mới).
  Ví dụ dữ liệu ngày 20/12/2026, tháng 11/2026: `GEN-NV-0005` 45 buổi ở Quận 1 + 30 buổi ở Quận 3.

## Phần 2 – So sánh Original và tối ưu (trang “Demo hiệu năng”)

Mỗi nút chạy cùng một thao tác trên cả hai CSDL rồi hiển thị bảng so sánh. Chụp màn hình kết quả để đưa vào báo cáo.

### Bước 7. Check-in giờ cao điểm (vấn đề 1)
- Nhập 200 lượt, 10 luồng song song → Chạy.
- **Mong đợi:** Original trung bình ~490 ms (P95 ~720 ms), FitLifeHub ~3,5 ms (P95 ~7 ms, đạt yêu cầu dưới 50 ms).
- Giải thích: lược đồ không lưu MaHV trong `CHECKIN`/`GOI_DANGKY` nên phải đi CHECKIN → GOI_DANGKY → HOADON.
  Original quét các bảng này; FitLifeHub dùng `IX_HD_MaHV`, `IX_GOIDK_HD` và filtered index `IX_CI_DangMo`
  (chỉ chứa lượt chưa check-out), cộng khóa `sp_getapplock` theo hội viên để hai lần quét thẻ cùng lúc không tạo hai lượt.
- Lưu ý: chạy 50 luồng thì P95 phụ thuộc nhiều vào số nhân CPU của máy demo.

### Bước 8. Đặt trùng lịch PT (vấn đề 2)
- 20 yêu cầu đồng thời cùng HLV, cùng khung giờ, độ trễ 300 ms → Chạy.
- **Mong đợi:** Original **20/20 thành công → 20 lịch trùng (OVERBOOKING)**; FitLifeHub **1/20 thành công**, 19 yêu cầu còn lại
  nhận 50205. Ứng dụng tự dọn lịch demo sau khi chạy.
- Giải thích: FitLifeHub khóa `sp_getapplock` theo HLV rồi theo hội viên và kiểm tra trùng bên trong khóa.
  Thêm hai chốt chặn ở mức dữ liệu: unique index `UX_LH_HLV_KhungGio (MaNV, TGBatDau)` và trigger `trg_LICHHEN_PT_KhongTrungLich`
  (chặn cả lịch giao nhau một phần, kể cả khi INSERT thẳng không qua procedure).

### Bước 9. Thanh toán và cập nhật hạng (vấn đề 4)
- 20 hóa đơn → Chạy. **Mong đợi:** Original ~100 ms/hóa đơn (quét lại hóa đơn để tính chi tiêu 12 tháng),
  FitLifeHub ~1,2 ms (cộng dồn vào `CHITIEU_KY` và `LOYALTY`; job `sp_Loyalty_ChotKy` đầu tháng trừ kỳ quá 12 tháng).

### Bước 10. Báo cáo doanh thu và hoa hồng khi HLV điều chuyển (vấn đề 3, 5)
- Chọn tháng trước → Chạy.
- **Mong đợi:** Original gán toàn bộ buổi dạy cho chi nhánh **hiện tại** của HLV; FitLifeHub tách theo chi nhánh HLV công tác
  **tại ngày dạy** (bảng `TH_BUOIDAY_THANG`, trigger `trg_LICHHEN_PT_TongHopHoaHong`). Tổng số buổi và tổng tiền hai bên bằng nhau.
- Doanh thu 12 tháng: Original ~250 ms (quét HOADON + suy chi nhánh từng hóa đơn), FitLifeHub ~13 ms (đọc `TH_DOANHTHU_NGAY`),
  kết quả hai bên giống hệt nhau.

## Phần 3 – Xử lý lỗi kết nối (1 phút)

Chọn một trong các cách sau rồi tải lại trang bất kỳ:

| Thao tác | Mong đợi |
|---|---|
| Dừng dịch vụ SQL Server (`services.msc` → SQL Server → Stop) | Trang “Không kết nối được cơ sở dữ liệu” (503): server không phản hồi, kiểm tra dịch vụ và cổng 1433 |
| Sửa mật khẩu sai trong `appsettings.json` rồi chạy lại app | “Đăng nhập SQL Server thất bại” |
| Đổi tên CSDL trong chuỗi kết nối | “Không mở được cơ sở dữ liệu …” |

Bật lại dịch vụ → tải lại trang → ứng dụng hoạt động bình thường, không cần khởi động lại.

## Câu hỏi thường gặp khi bảo vệ

- **Vì sao không viết SQL trong code?** Toàn bộ nghiệp vụ và ràng buộc nằm trong procedure; app chỉ truyền tham số
  và hiển thị kết quả, nên đổi thiết kế vật lý (index, phi chuẩn hóa) không phải sửa app.
- **Lỗi nghiệp vụ truyền lên app thế nào?** Procedure `THROW 50xxx`; app nhận `SqlException.Number >= 50000`
  và hiển thị nguyên văn thông điệp tiếng Việt.
- **Chống SQL injection?** Mọi giá trị đi qua tham số của procedure (Dapper), không ghép chuỗi.
