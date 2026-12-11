# Câu hỏi đang mở

_Q1–Q6 đã chốt ngày 2026-12-11 → xem `decisions.md` D1–D6._

7. **Chọn module Ethernet nào để gắn vào GPIO của DE0-Nano?**
   - (a) **LAN8720 (RMII PHY, 100 Mbps)**, ~100k VND. Tự viết MAC và UDP/IP receive bằng RTL, DMA đưa dữ liệu thẳng vào SHA ("hash-on-the-fly"). Thông lượng ~11 MB/s. Giá trị nghiên cứu cao nhưng khó. *(Claude khuyên chọn)*
   - (b) **W5500 (SPI, có sẵn TCP/IP cứng)**, ~120k VND. Dễ làm nhưng chỉ ~1–3 MB/s, phần cứng tự làm ít hơn.
   - Có thể mua cả hai, dùng W5500 làm phương án dự phòng.
8. **Module microSD:** board không có khe SD → mua breakout microSD (~20k VND). Đọc ở SPI mode trước, sau đó nâng lên SD 4-bit mode nếu còn thời gian. Đồng ý không?
9. **Định dạng video:** raw QVGA 320x240 RGB565 (153,6 KB/frame, khoảng 30 fps ≈ 4,6 MB/s, cho phép băm từng frame) hay file nén H.264/MP4 (băm theo chunk)? *(Claude khuyên: raw QVGA cho demo chính)*
10. **Hạn nộp và định dạng báo cáo:** khi nào bảo vệ? Trường có template báo cáo không?
11. **Phần mềm phía PC:** viết bằng Python (OpenCV để hiển thị video và overlay) có ổn không?
12. **Đổi board hay giữ DE0-Nano?** Đề xuất của Claude (2026-12-11):
    - **DE2-115** (Cyclone IV E EP4CE115, cùng dòng Cyclone IV với DE0-Nano): 114k LE, 128 MB SDRAM, 2 cổng Gigabit Ethernet (nối thẳng vào FPGA), khe SD, VGA. Vẫn dùng Quartus, không phải thay đổi quyết định nào khác. Nên hỏi mượn ở lab của trường. *(Lựa chọn số 1)*
    - **Nexys A7-100T** (Xilinx Artix-7): 101k LC, 128 MB DDR2, Ethernet 10/100 (PHY LAN8720 RMII), khe microSD, VGA. Phải chuyển sang Vivado.
    - **Nexys Video** (Artix-7 200T): Gigabit Ethernet, HDMI in/out, khe SD, 512 MB DDR3. Hợp nhất cho ứng dụng video nhưng đắt.
    - **Giữ DE0-Nano**, mua thêm module LAN8720 + microSD (~150k VND). Làm được nhưng chật tài nguyên và phải đi dây thủ công.
