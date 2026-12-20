# FitLife Hub – Ứng dụng demo (CSC12002, giai đoạn 2)

Ứng dụng web ASP.NET Core MVC (**.NET 10**) minh họa các chức năng chính của FitLife Hub. Mọi thao tác dữ liệu
đều đi qua **stored procedure** (Dapper, `CommandType.StoredProcedure`), không có câu SQL viết thẳng trong code.

Ứng dụng chạy trên **hai CSDL của nhóm** (tạo bằng `database_original/` và `database_optimized/` trong repo nhóm),
cùng dữ liệu, để so sánh trước/sau tối ưu:

| CSDL | Vai trò |
|---|---|
| `FitLifeHub_Original` | Bản chưa tối ưu: chỉ PK/FK/UNIQUE/CHECK của nhóm, procedure viết theo cách “ngây thơ” |
| `FitLifeHub` | Bản tối ưu (`database_optimized/4..8`): partition CHECKIN theo tháng, index, bảng tổng hợp, function, trigger, khóa `sp_getapplock` chống đặt trùng lịch PT, loyalty cộng dồn |

Hai bản dùng **cùng tên procedure và tham số**, nên chỉ cần chọn CSDL ở góc phải thanh menu là toàn bộ ứng dụng
chuyển sang CSDL kia. Procedure của app **không thêm hay sửa cột/bảng nào** của nhóm.

## Cấu trúc thư mục

```
db-nhom/                      Procedure của app, viết trên đúng 25 bảng của nhóm
  01_app_chung.sql            Kiểu bảng, sequence, 2 view, ~35 procedure dùng chung (chạy trên cả hai CSDL)
  02_app_original.sql         6 procedure bản chưa tối ưu (FitLifeHub_Original)
  03_app_optimized.sql        Procedure bản tối ưu (FitLifeHub), dùng bảng tổng hợp/function của database_optimized
  04_du_lieu_demo.sql         40 hội viên demo có gói còn hạn (+ 3 HLV điều chuyển nếu dữ liệu chưa có)
  setup-app.ps1 / .sh         Chạy 01-04 theo đúng thứ tự trên cả hai CSDL
docs/
  KICH_BAN_DEMO.md            Kịch bản demo từng bước, kèm kết quả mong đợi
  HOP_DONG_STORED_PROCEDURE.md  Danh sách procedure app gọi: tham số, kết quả, mã lỗi
  GOP_Y_CODE_NHOM.md          Những lỗi/thiếu sót tìm thấy khi chạy code của nhóm và cách sửa
  screenshots/                Ảnh chụp các màn hình chính (trên dữ liệu của nhóm)
src/FitLifeHub.Web/           Ứng dụng web
tests/FitLifeHub.Tests/       Kiểm thử đơn vị + tích hợp
```

## Cài đặt

Cách nhanh nhất: chạy `CaiDat_TatCa.bat` ở **thư mục gốc repo** (một lệnh tạo cả hai CSDL, nạp dữ liệu mẫu, cài index/
partition/trigger/procedure và ghi chuỗi kết nối cho app). Hướng dẫn từng bước cho Windows: `../docs/HUONG_DAN_CAI_DAT_WINDOWS.md`.

Yêu cầu: SQL Server 2019/2022 (Developer hoặc Express), **.NET 10 SDK**, Python 3.10+ và ODBC Driver 18 for SQL Server.

Nếu chỉ sửa procedure của app và muốn cài lại, dùng `python ../CaiDat_TatCa.py --chi-procedure` (hoặc `db-nhom/setup-app.ps1`,
cần `sqlcmd`). `03_app_optimized.sql` dùng bảng tổng hợp và function của `../database_optimized/4..8`, nên phải cài các file đó trước.

**3. Sửa chuỗi kết nối** nếu không dùng Windows Authentication: `CaiDat_TatCa` đã ghi vào `src/FitLifeHub.Web/appsettings.Development.json`
(file riêng từng máy, không commit). Chưa có thì tạo file đó với nội dung:

```json
"ConnectionStrings": {
  "FitLifeHub":          "Server=localhost;Database=FitLifeHub;User Id=sa;Password=...;TrustServerCertificate=True;Connect Timeout=5",
  "FitLifeHub_Original": "Server=localhost;Database=FitLifeHub_Original;User Id=sa;Password=...;TrustServerCertificate=True;Connect Timeout=5"
}
```

Với SQL Express, đổi `Server=localhost` thành `Server=localhost\SQLEXPRESS`.

**4. Chạy ứng dụng:**

```powershell
cd src/FitLifeHub.Web
dotnet run --urls http://localhost:5080
```

Mở http://localhost:5080. Trang chủ hiển thị trạng thái kết nối tới cả hai CSDL.

## Chức năng

| Màn hình | Procedure chính | Loại |
|---|---|---|
| Hội viên: tìm kiếm, đăng ký, cập nhật, xem gói và lịch sử | `sp_HoiVien_*` | Đọc + ghi |
| Check-in / check-out tại cửa | `sp_CheckIn`, `sp_CheckOut` | Ghi, tần suất cao |
| Lịch PT: xem lịch HLV, đặt, hủy (hoàn buổi nếu trước 4 giờ), hoàn thành, đánh giá | `sp_DatLichPT`, `sp_HuyLichPT`, ... | Ghi, có tranh chấp |
| Bán hàng: lập hóa đơn gói + sản phẩm, thanh toán, tích điểm, xét hạng | `sp_HoaDon_Tao` (TVP), `sp_ThanhToanHoaDon` | Ghi, nhiều bảng |
| Báo cáo doanh thu theo ngày/tháng/quý/năm, tỷ lệ lấp đầy, phân bổ hạng, tồn kho | `sp_BaoCao_*` | Đọc, tổng hợp |
| Nhân sự: điều chuyển HLV, lịch sử công tác, hoa hồng theo tháng | `sp_NhanSu_*`, `sp_TinhHoaHong` | Đọc + ghi |
| Demo hiệu năng: chạy song song trên Original và tối ưu, đo thời gian | (gọi các procedure trên) | So sánh |

Cuối mỗi trang có bảng **“Lệnh SQL trong lần tải trang này”**: tên procedure, CSDL, thời gian chạy, số dòng và
kết quả (OK hoặc mã lỗi). Dùng bảng này khi chụp minh chứng trước/sau tối ưu.

## Kết quả đo trên dữ liệu mẫu

70.000 hội viên, 349.839 hóa đơn, 866.719 lượt check-in, 159.043 lịch PT (`GenerateSampleData.py` bản 2, seed mặc định),
SQL Server 2022 trên máy 4 nhân, đo bằng `../benchmark/DoHieuNang.py` ngày 20/12/2026:

| Kịch bản | FitLifeHub_Original | FitLifeHub |
|---|---|---|
| Check-in, 200 lượt, 10 luồng | TB 488 ms, P95 718 ms | TB 3,5 ms, P95 6,7 ms |
| 20 yêu cầu đặt cùng HLV, cùng giờ | 20/20 thành công → 20 lịch trùng | 1/20 thành công |
| Thanh toán + xét hạng | TB 101 ms | TB 1,2 ms |
| Doanh thu 12 tháng | 248 ms | 13 ms |
| Lấp đầy theo giờ, 1 chi nhánh 1 ngày | 1.544 ms | 0,8 ms |
| Hoa hồng tháng | 39 ms (sai chi nhánh với HLV điều chuyển) | 0,9 ms (đúng) |

## Xử lý lỗi

- **Lỗi nghiệp vụ**: procedure `THROW 50xxx, N'thông báo tiếng Việt'`. Ứng dụng hiển thị nguyên văn thông báo
  ngay trên form (danh sách mã lỗi trong `docs/HOP_DONG_STORED_PROCEDURE.md`).
- **Dữ liệu đầu vào**: kiểm tra ở form trước (CCCD 12 số, SĐT 10 số, ngày sinh trong quá khứ, giờ đặt lịch 5–21h, ...),
  procedure kiểm tra lại lần nữa.
- **Lỗi kết nối**: sai tên server/cổng, SQL Server tắt, sai mật khẩu, chưa tạo CSDL, hết thời gian chờ đều được
  chuyển thành trang “Không kết nối được cơ sở dữ liệu” (HTTP 503) với hướng dẫn cụ thể, không lộ stack trace.

## Kiểm thử

```powershell
dotnet test                                  # chỉ chạy unit test (integration tự bỏ qua)
$env:FITLIFE_SQL="Server=localhost;User Id=sa;Password=...;TrustServerCertificate=True"
dotnet test                                  # chạy cả integration test trên hai CSDL của nhóm
```

Kết quả lần chạy gần nhất (20/12/2026, .NET 10, dữ liệu mẫu bản 2 + thiết kế vật lý): 28/28 test đạt.

## Ghi chú cho nhóm

App chỉ phụ thuộc vào **tên procedure, tham số và cột kết quả** trong `docs/HOP_DONG_STORED_PROCEDURE.md`. Nhóm đổi index,
partition hay thêm bảng tổng hợp trong `database_optimized/` thoải mái, miễn giữ đúng hợp đồng đó.
