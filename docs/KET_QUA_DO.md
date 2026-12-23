# Kết quả đo hiệu năng trước/sau tối ưu (20/12/2026 05:51, server localhost)

> Đo trên máy thử (SQL Server 2022 trong Docker, 4 nhân, dữ liệu mặc định 70.000 hội viên). Trên máy của nhóm số tuyệt đối sẽ khác; chạy lại `python benchmark\DoHieuNang.py` để lấy số của máy mình (hướng dẫn, Bước 5).

Mỗi phép đo chạy nóng 1 lần rồi lặp lại; thời gian đo phía client (gồm cả mạng nội bộ), logical reads lấy từ sys.dm_exec_sessions của chính phiên đo.

| Vấn đề | Chức năng | Số lần | Trước: TB ms | Trước: logical reads | Sau: TB ms | Sau: logical reads | Nhanh hơn |
|---|---|---|---|---|---|---|---|
| VĐ1 | Check-in: xác thực gói + ghi lượt (sp_CheckIn) | 60 | 79.1 | 16,227 | 0.8 | 101 | 102x |
| VĐ1 | Tra cứu lịch sử tập 6 tháng của hội viên (sp_HoiVien_LichSu) | 30 | 162.7 | 18,846 | 1.1 | 169 | 142x |
| VĐ4 | Thanh toán + tích điểm + xét hạng (sp_ThanhToanHoaDon) | 30 | 100.6 | 12,072 | 1.2 | 150 | 87x |
| VĐ3 | Doanh thu 12 tháng theo tháng, mọi chi nhánh (sp_BaoCao_DoanhThu) | 10 | 248.2 | 14,473 | 13.0 | 68 | 19x |
| VĐ3 | Tỷ lệ lấp đầy theo giờ của 1 chi nhánh, 1 ngày (sp_BaoCao_LapDayTheoGio) | 30 | 1543.6 | 163,305 | 0.8 | 141 | 2021x |
| VĐ5 | Hoa hồng HLV tháng trước theo chi nhánh (sp_TinhHoaHong) | 10 | 39.4 | 32,419 | 0.9 | 400 | 45x |

## Vấn đề 1: check-in giờ cao điểm, 10 luồng đồng thời x 20 lượt

| CSDL | Số lượt | TB ms | P95 ms | Lỗi |
|---|---|---|---|---|
| Trước (FitLifeHub_Original) | 200 | 488.0 | 717.8 | 0 |
| Sau (FitLifeHub) | 200 | 3.5 | 6.7 | 0 |

## Vấn đề 2: 20 yêu cầu đặt cùng một HLV, cùng khung giờ, gửi cùng lúc

| CSDL | Yêu cầu | Thành công | Bị từ chối | Số lịch trùng được ghi |
|---|---|---|---|---|
| Trước (FitLifeHub_Original) | 20 | 20 | 0 | 20 |
| Sau (FitLifeHub) | 20 | 1 | 19 | 1 |
