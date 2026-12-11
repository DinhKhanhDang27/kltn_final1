# Nhật ký quyết định

Định dạng: `## [YYYY-MM-DD] Tiêu đề` → Quyết định / Lý do / Phương án đã loại.

## [2026-12-11] D1 — Board FPGA: Terasic DE0-Nano (Cyclone IV E, EP4CE22F17C6N)
- **Quyết định:** dùng board DE0-Nano mà người dùng đang có.
- **Tài nguyên:** 22.320 LE, 594 Kbit M9K (~74 KB), 66 bộ nhân 18x18, 4 PLL, 32 MB SDRAM 16-bit, EPCS64 (manual v1.9: "Modified Altera EPCS16 to be Spansion EPCS64"), 2 header GPIO 40 chân, thạch anh 50 MHz, USB-Blaster tích hợp, 8 LED, 2 nút bấm, 4 DIP switch.
- **Board KHÔNG có:** Ethernet, khe SD, HDMI/VGA, camera → phải gắn module ngoài qua GPIO (xem câu hỏi mở Q7, Q8).
- **Hệ quả:**
  - Bỏ hướng camera + HDMI overlay. Video đến từ PC, kết quả VERIFIED/TAMPERED hiển thị trên ứng dụng phía PC.
  - Băng thông vào bị giới hạn bởi Ethernet 100 Mbps (~11 MB/s) → dùng video raw độ phân giải thấp (QVGA) hoặc video nén.
  - Thông lượng accelerator được đo riêng (dữ liệu nạp sẵn trong SDRAM), tách khỏi số đo end-to-end.
  - Logic bị giới hạn ở 22k LE → cụm SHA trên FPGA khoảng 2–4 lõi. Bản ASIC có thể nhiều lõi hơn.
  - Phải tự viết hoặc tích hợp SDRAM controller.

## [2026-12-11] D2 — Physical design: OpenLane2 / OpenROAD (mã nguồn mở)
- **Quyết định:** dùng OpenLane2 + OpenROAD. PDK mặc định là SKY130 (sẽ cân nhắc IHP SG13G2 sau).
- **Lý do:** miễn phí và ra GDSII thật. Máy đã có sẵn OpenROAD và Yosys có plugin slang (đọc được SystemVerilog của Ibex).

## [2026-12-11] D3 — CPU: Ibex (lowRISC), không tự viết
- **Quyết định:** dùng lõi Ibex RV32IMC.
- **Lý do:** đã được kiểm chứng kỹ, dùng trong OpenTitan, viết bằng SystemVerilog. Công sức dồn vào accelerator, bus, SoC và physical design.
- **Lưu ý:** Ibex giao tiếp bộ nhớ qua giao thức riêng (req/gnt/rvalid, kiểu OBI) → cần bridge sang bus của SoC. Khả năng Quartus đọc được SystemVerilog của Ibex cần kiểm tra sớm; phương án dự phòng là chuyển sang Verilog bằng sv2v.
- **Đã loại:** tự viết RV32IMC (tốn thời gian, rủi ro cao).

## [2026-12-11] D4 — Ngôn ngữ HDL: SystemVerilog
- Viết RTL bằng SystemVerilog, chỉ dùng tập con tổng hợp được trên cả Quartus và Yosys (slang).

## [2026-12-11] D5 — Loại đồ án: đồ án tốt nghiệp hướng nghiên cứu
- Cần thư mục tài liệu tham khảo → đã tạo `docs/references/`.
- Báo cáo cần có phần so sánh với các công trình liên quan (throughput/area, Fmax, LE).

## [2026-12-11] D6 — Nguồn video: truyền từ PC qua Ethernet (+ thẻ SD nếu có)
- **Quyết định:** PC gửi video sang board qua Ethernet. Bổ sung đọc thẻ SD làm nguồn thứ hai.
- **Thực tế:** DE0-Nano không có cổng Ethernet hay khe SD → cần module gắn ngoài qua GPIO.
