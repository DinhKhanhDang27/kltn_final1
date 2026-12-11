# Tổng quan dự án

**Tên tạm:** Secure Video Provenance SoC — RISC-V SoC + bộ tăng tốc SHA-256
**Bắt đầu:** 2026-12-11
**Mục tiêu thời gian:** 2–3 tuần (khối lượng tương đương ~1 năm làm thủ công)

## Mục tiêu
- SoC đầy đủ: CPU, bus, ngoại vi, bộ tăng tốc SHA-256.
- Nạp và chạy trên FPGA.
- Làm physical design đến GDSII.
- Ứng dụng mức cao: xác thực / chống giả mạo luồng video (không chỉ text).

## Kiến trúc đề xuất (CHƯA CHỐT)
- CPU: RV32IMC tự viết, pipeline 5 tầng.
- Bus: AXI4 (đường dữ liệu chính) + APB (ngoại vi).
- Ngoại vi: UART, GPIO, Timer, SPI, I2C, PLIC/CLINT, DMA, video-in (camera DVP), video-out (HDMI overlay).
- Accelerator: cụm N lõi SHA-256 + HMAC + Merkle scheduler.
- Hai cấu hình: FPGA (có DDR/video) và ASIC (lõi + SRAM + QSPI).
- Physical design: OpenLane2/OpenROAD (SKY130 hoặc IHP SG13G2) hoặc tool thương mại nếu có.

## Trạng thái hiện tại
- [x] Brainstorm ý tưởng ban đầu (session 01)
- [ ] Chốt board FPGA, toolchain, CPU, ngôn ngữ HDL
- [ ] Viết spec chi tiết (memory map, register map)
- [ ] Dựng repo
