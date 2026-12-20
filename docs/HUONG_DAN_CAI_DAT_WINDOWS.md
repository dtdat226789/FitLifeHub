# Hướng dẫn dựng CSDL và kết nối ứng dụng FitLife Hub trên Windows

Làm xong hướng dẫn này bạn sẽ có:

- Hai CSDL trên SQL Server của máy bạn, cùng một bộ dữ liệu mẫu (70.000 hội viên, khoảng 350.000 hóa đơn, 870.000 lượt check-in, 160.000 lịch PT):
  - `FitLifeHub_Original`: bản **chưa tối ưu** (chỉ có bảng, khóa, CHECK của nhóm).
  - `FitLifeHub`: bản **tối ưu** (partition, index, bảng tổng hợp, function, trigger).
- Ứng dụng web chạy ở `http://localhost:5080`, kết nối được cả hai CSDL, chuyển qua lại ở góc phải thanh menu.

Thời gian: cài phần mềm lần đầu khoảng 30–45 phút, cài CSDL khoảng 5–10 phút.

---

## Bước 1. Cài phần mềm (chỉ làm một lần)

| Phần mềm | Dùng để | Tải ở đâu | Lưu ý khi cài |
|---|---|---|---|
| **SQL Server 2022 hoặc 2025, bản Developer** (miễn phí) | Chạy CSDL | https://www.microsoft.com/sql-server/sql-server-downloads | Chọn kiểu cài **Basic**. Bản 2025 có 2 loại Developer, chọn loại nào cũng được. Bản **Express** cũng chạy được. |
| **SQL Server Management Studio (SSMS)** | Xem dữ liệu, chụp execution plan cho báo cáo | https://learn.microsoft.com/ssms/install/install | Không bắt buộc để chạy app, nhưng cần khi chụp minh chứng. |
| **ODBC Driver 18 for SQL Server** (x64) | Python nạp dữ liệu vào SQL Server | https://learn.microsoft.com/sql/connect/odbc/download-odbc-driver-for-sql-server | Bấm cài là xong. Nếu máy đã có bản 17 thì cũng dùng được. |
| **Python 3.10 trở lên** | Chạy script cài đặt và sinh dữ liệu | https://www.python.org/downloads/ | Ở màn hình đầu tiên, **tick “Add python.exe to PATH”**. |
| **.NET 10 SDK** | Chạy ứng dụng web | https://dotnet.microsoft.com/download | Máy bạn đã có. |

Kiểm tra: mở **Command Prompt** (gõ `cmd` ở Start) và chạy

```bat
python --version
dotnet --version
```

Hai lệnh đều phải in ra số phiên bản. Nếu `python` báo không tìm thấy, thử `py --version`; nếu vẫn không được thì cài lại Python và nhớ tick “Add to PATH”.

### Biết tên server của bạn

| Bạn cài | Tên server dùng trong các lệnh dưới |
|---|---|
| Developer, cài Basic (mặc định) | `localhost` |
| Express | `localhost\SQLEXPRESS` |
| Instance đặt tên riêng | `localhost\TenInstance` |

Không chắc thì mở SSMS: ô **Server name** ở màn hình đăng nhập chính là tên này. Bấm **Connect** được bằng
**Windows Authentication** nghĩa là các bước sau dùng được mặc định, không cần tài khoản `sa`.

---

## Bước 2. Giải nén mã nguồn

Giải nén `FitLifeHub-HoanThien.zip` vào một thư mục **không có dấu và khoảng trắng** cho dễ gõ lệnh, ví dụ `D:\FitLifeHub`.
Bên trong có:

```
D:\FitLifeHub
├─ CaiDat_TatCa.bat          <- chạy file này
├─ CaiDat_TatCa.py
├─ database\partition\       partition bảng CHECKIN (thiết kế của nhóm) + phân tích, ảnh chụp
├─ database_original\        script tạo CSDL chưa tối ưu (của nhóm, đã sửa lỗi)
├─ database_optimized\       script tạo CSDL tối ưu + thiết kế vật lý (4_Partition ... 8_Trigger)
├─ scripts_database\sample_data\GenerateSampleData.py   sinh dữ liệu mẫu
├─ benchmark\                đo trước/sau, kiểm tra dữ liệu, script chụp SSMS
├─ app\                      ứng dụng web (ASP.NET Core MVC, .NET 10)
└─ docs\                     hướng dẫn và tài liệu thiết kế
```

---

## Bước 3. Cài CSDL bằng một lệnh

Mở Command Prompt rồi chạy (đổi `D:\FitLifeHub` cho đúng chỗ bạn giải nén):

```bat
cd /d D:\FitLifeHub
CaiDat_TatCa.bat
```

Các trường hợp khác:

```bat
REM SQL Server Express
CaiDat_TatCa.bat --server "localhost\SQLEXPRESS"

REM Đăng nhập bằng tài khoản SQL (sa) thay vì Windows Authentication
CaiDat_TatCa.bat --server localhost --user sa --password "MatKhauCuaBan"

REM Đã có hai CSDL từ trước (ví dụ cài theo cách cũ): XÓA và tạo lại từ đầu
CaiDat_TatCa.bat --tao-lai
```

Script tự làm theo thứ tự sau và in tiến độ từng bước:

1. Tạo `FitLifeHub_Original`: `0_CreateDatabase` → `1_CreateTables` → `2_AddConstraints`.
2. Tạo `FitLifeHub`: `0` → `1` → `2` → `database\partition\1_CreatePartition.sql` (phân vùng bảng CHECKIN theo tháng) → `4_Partition` (cửa sổ trượt).
3. Cài `pyodbc` nếu thiếu, sinh dữ liệu mẫu tính đến **hôm nay**, nạp **cùng một bộ dữ liệu** vào cả hai CSDL (bước lâu nhất, 3–6 phút).
4. Trên `FitLifeHub`: `5_Index` → `6_Function` → `7_BangTongHop_Job` → `8_Trigger`.
5. Cài procedure của ứng dụng: `app\db-nhom\01` (cả hai) → `02` (Original) → `03` (FitLifeHub) → `04` dữ liệu demo (cả hai).
6. Ghi chuỗi kết nối vào `app\src\FitLifeHub.Web\appsettings.Development.json`. File này riêng cho từng máy, đã nằm trong `.gitignore` nên không bị đẩy lên GitHub.

Khi thấy dòng **HOÀN TẤT** và bảng số dòng của hai CSDL giống nhau là xong:

```
== Số dòng các bảng lớn
   FitLifeHub_Original  hội viên   70,040 | hóa đơn  349,839 | check-in   866,719 | lịch PT  159,043
   FitLifeHub           hội viên   70,040 | hóa đơn  349,839 | check-in   866,719 | lịch PT  159,043
```

(Số liệu trên là của lần chạy ngày 20/12/2026; chạy ngày khác số dòng sẽ hơi khác vì dữ liệu tính đến ngày chạy.)

> Không cần `sqlcmd`: script chạy các file `.sql` qua Python. Bạn vẫn có thể mở từng file trong SSMS và bấm F5 theo đúng
> thứ tự ở trên nếu muốn tự làm tay.

---

## Bước 4. Chạy ứng dụng

```bat
cd /d D:\FitLifeHub\app\src\FitLifeHub.Web
dotnet run --urls http://localhost:5080
```

Mở trình duyệt vào **http://localhost:5080**. Trang chủ có hai thẻ “Tối ưu (FitLifeHub)” và “Chưa tối ưu (FitLifeHub_Original)”,
cả hai phải báo **Kết nối thành công**. Dừng ứng dụng bằng `Ctrl + C`.

### Ứng dụng lấy chuỗi kết nối ở đâu?

`dotnet run` chạy ở môi trường Development nên đọc `appsettings.Development.json` (bước 3 đã ghi sẵn), đè lên `appsettings.json`.
Nếu cần sửa tay (đổi server, mật khẩu), mở file đó bằng Notepad (chưa có thì tạo mới với nội dung dưới đây):

```json
{
  "ConnectionStrings": {
    "FitLifeHub":          "Server=localhost;Database=FitLifeHub;Trusted_Connection=True;TrustServerCertificate=True;Connect Timeout=5",
    "FitLifeHub_Original": "Server=localhost;Database=FitLifeHub_Original;Trusted_Connection=True;TrustServerCertificate=True;Connect Timeout=5"
  }
}
```

- SQL Express: `Server=localhost\\SQLEXPRESS` (trong JSON dấu `\` phải viết thành `\\`).
- Đăng nhập bằng `sa`: thay `Trusted_Connection=True` bằng `User Id=sa;Password=MatKhauCuaBan`.

Sửa xong thì tắt app (`Ctrl + C`) và chạy lại `dotnet run`.

---

## Bước 5. Kiểm tra và đo trước/sau (cho báo cáo)

```bat
cd /d D:\FitLifeHub\benchmark
python DoHieuNang.py
```

(Thêm `--server "localhost\SQLEXPRESS"` hoặc `--user sa --password "..."` giống bước 3 nếu cần.) Script đo 5 vấn đề trên cả hai CSDL,
in bảng so sánh và lưu vào `benchmark\ket_qua_do.md`. Mọi thao tác ghi đều được ROLLBACK hoặc dọn lại, dữ liệu không đổi.

Để chụp màn hình trong SSMS:

- `benchmark\KiemTraDuLieu.sql`: 13 phép kiểm tra ràng buộc nghiệp vụ, cột `SoViPham` phải bằng 0.
- `benchmark\SoSanh_SSMS.sql`: bấm `Ctrl + M` (bật Actual Execution Plan), bôi đen từng khối rồi F5, chụp tab Messages (logical reads, thời gian)
  và tab Execution plan của bản TRƯỚC và SAU.

Kịch bản demo trên giao diện: `app\docs\KICH_BAN_DEMO.md`.

---

## Bước 6. Việc định kỳ (khi demo nhiều ngày liền)

Bản tối ưu có job tổng hợp lượt check-in hằng đêm, chốt kỳ loyalty đầu tháng và thêm partition tháng mới. Chạy tay trước buổi demo:

```bat
sqlcmd -S localhost -E -d FitLifeHub -Q "EXEC dbo.sp_Job_HangDem"
```

hoặc trong SSMS: `EXEC FitLifeHub.dbo.sp_Job_HangDem;`. Bản Developer có SQL Server Agent để lên lịch chạy hằng đêm; bản Express
không có Agent, dùng Windows Task Scheduler gọi lệnh trên. Không chạy job thì app vẫn đúng: báo cáo lấp đầy của các ngày chưa tổng hợp
được tính trực tiếp từ bảng CHECKIN.

Dữ liệu mẫu tính đến ngày cài. Nếu buổi demo cách ngày cài vài tuần, chạy lại `CaiDat_TatCa.bat --tao-lai` để có gói còn hạn và lịch PT sắp tới.

---

## Lỗi thường gặp

| Thông báo | Nguyên nhân và cách sửa |
|---|---|
| `Không kết nối được SQL Server 'localhost'` | Dịch vụ SQL Server chưa chạy: mở `services.msc`, tìm **SQL Server (MSSQLSERVER)** (Express: **SQL Server (SQLEXPRESS)**) → Start. Hoặc sai tên server: xem mục “Biết tên server của bạn”. |
| `Login failed for user ...` | Dùng Windows Authentication mà tài khoản Windows chưa có quyền trên SQL Server, hoặc sai mật khẩu `sa`. Đăng nhập SSMS bằng tài khoản quản trị rồi cấp quyền, hoặc dùng `--user sa --password ...` (cần bật SQL Server Authentication: SSMS → chuột phải server → Properties → Security → SQL Server and Windows Authentication mode, rồi restart dịch vụ). |
| `Không tìm thấy 'ODBC Driver 18 for SQL Server'` | Chưa cài ODBC Driver 18 (bước 1). Cài xong mở lại Command Prompt. |
| `CSDL FitLifeHub đã có ... hội viên` | Đã cài từ trước. Chạy lại với `--tao-lai` (xóa và tạo lại), hoặc `python CaiDat_TatCa.py --chi-procedure` nếu chỉ muốn cài lại index/trigger/procedure. |
| `'python' is not recognized` | Python chưa vào PATH. Cài lại Python, tick “Add python.exe to PATH”, mở Command Prompt mới. |
| `pip install pyodbc` lỗi mạng | Máy cần Internet lần đầu để tải pyodbc. Hoặc tự chạy `python -m pip install pyodbc` khi có mạng. |
| App báo “Không kết nối được cơ sở dữ liệu” (503) | Chuỗi kết nối trong `appsettings.Development.json` sai server/mật khẩu, hoặc SQL Server đang tắt. Trang lỗi ghi rõ nguyên nhân cụ thể. |
| `dotnet run` báo port 5080 đang dùng | Đổi sang port khác: `dotnet run --urls http://localhost:5090`. |
| Chạy file `.bat` thấy chữ tiếng Việt lỗi font | Chỉ là hiển thị của cửa sổ cmd cũ; kết quả cài vẫn đúng. Dùng **Windows Terminal** để hiển thị đẹp hơn. |
