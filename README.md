# FitLifeHub – CSC12002 Cơ sở dữ liệu nâng cao (đồ án 2627.ADB.01, giai đoạn 2)

Hệ thống quản lý chuỗi 12 phòng tập FitLife Hub trên SQL Server, gồm hai CSDL cùng dữ liệu để so sánh trước/sau tối ưu
và một ứng dụng web minh họa.

| Thư mục | Nội dung |
|---|---|
| `database/partition/` | Partition bảng `CHECKIN` theo tháng: script, phân tích, số đo, ảnh chụp |
| `database_original/` | CSDL `FitLifeHub_Original`: bản chưa tối ưu (bảng, khóa, CHECK) |
| `database_optimized/` | CSDL `FitLifeHub`: cùng lược đồ + thiết kế vật lý (partition của nhóm, rồi `4_Partition` → `8_Trigger`) |
| `scripts_database/sample_data/` | `GenerateSampleData.py`: sinh và nạp dữ liệu mẫu (70.000 hội viên, khoảng 3 triệu dòng) |
| `benchmark/` | Đo trước/sau, kiểm tra chất lượng dữ liệu, script chụp minh chứng SSMS |
| `app/` | Ứng dụng web ASP.NET Core MVC (.NET 10), mọi thao tác qua stored procedure |
| `docs/` | Hướng dẫn cài đặt Windows, thiết kế vật lý, kết quả đo, danh sách thay đổi |

## Bắt đầu nhanh (Windows)

```bat
CaiDat_TatCa.bat
cd app\src\FitLifeHub.Web
dotnet run --urls http://localhost:5080
```

`CaiDat_TatCa.bat` tạo hai CSDL, nạp dữ liệu, cài thiết kế vật lý và procedure (5 đến 10 phút), rồi ghi chuỗi kết nối cho app.

- Từng bước, phần mềm cần cài, xử lý lỗi: [docs/HUONG_DAN_CAI_DAT_WINDOWS.md](docs/HUONG_DAN_CAI_DAT_WINDOWS.md)
- Giải pháp cho 5 vấn đề và số đo: [docs/THIET_KE_VAT_LY.md](docs/THIET_KE_VAT_LY.md)
- Thay đổi so với bản trước: [docs/NHUNG_GI_DA_HOAN_THIEN.md](docs/NHUNG_GI_DA_HOAN_THIEN.md)
- Kết quả đo trên máy thử: [docs/KET_QUA_DO.md](docs/KET_QUA_DO.md)
