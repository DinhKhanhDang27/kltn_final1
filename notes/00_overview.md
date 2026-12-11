# Tổng quan dự án

**Tên tạm:** Secure Video Provenance SoC — RISC-V SoC + bộ tăng tốc SHA-256
**Bắt đầu:** 2026-12-11
**Mục tiêu thời gian:** 2–3 tuần (khối lượng tương đương ~1 năm làm thủ công)

## Mục tiêu
- SoC đầy đủ: CPU, bus, ngoại vi, bộ tăng tốc SHA-256.
- Nạp và chạy trên FPGA.
- Làm physical design đến GDSII.
- Ứng dụng mức cao: xác thực / chống giả mạo luồng video (không chỉ text).

## Kiến trúc (cập nhật 2026-12-11 sau khi chốt D1–D6)
- **Board:** DE0-Nano (Cyclone IV E, 22k LE, 32 MB SDRAM). Không có Ethernet, SD, HDMI → dùng module ngoài.
- **CPU:** Ibex RV32IMC (lowRISC).
- **Bus:** bus chính AXI4 (hoặc TL-UL/OBI, chưa chốt) + APB cho ngoại vi.
- **Bộ nhớ:** on-chip RAM/BootROM (M9K) + SDRAM controller (32 MB).
- **Ngoại vi:** UART, GPIO, Timer, SPI, PLIC/CLINT, DMA, Ethernet (module ngoài), microSD (module ngoài).
- **Accelerator:** cụm SHA-256 (2–4 lõi trên FPGA, nhiều hơn trên ASIC) + HMAC + Merkle scheduler.
- **Ứng dụng:** PC stream video qua Ethernet → SoC băm từng frame, tạo hash chain + HMAC → trả kết quả → app PC hiển thị VERIFIED/TAMPERED.
- **Hai cấu hình:** FPGA (SDRAM, Ethernet, SD) và ASIC (lõi + SRAM + QSPI/UART).
- **Toolchain:** Quartus 24.1 std, Questa FSE, Verilator, Icarus, Yosys + slang, SBY (formal), OpenROAD, riscv-none-elf-gcc 15.2, Spike (Ibex cosim), Verible. Còn thiếu: cocotb, OpenLane2, PDK SKY130.

## Trạng thái hiện tại
- [x] Brainstorm ý tưởng ban đầu (session 01)
- [x] Chốt board, toolchain, CPU, HDL, loại đồ án, nguồn video (D1–D6)
- [x] Tạo thư mục tài liệu tham khảo `docs/references/`
- [ ] Trả lời Q7–Q11 (module Ethernet/SD, định dạng video, deadline, app PC)
- [ ] Cài cocotb, OpenLane2 + PDK SKY130
- [ ] Viết spec chi tiết (memory map, register map)
- [ ] Cập nhật đề xuất lên v2 (bỏ camera/HDMI)
