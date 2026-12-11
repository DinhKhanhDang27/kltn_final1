# Tổng quan dự án

**Tên tạm:** Secure Video Provenance SoC — RISC-V SoC + bộ tăng tốc SHA-256
**Bắt đầu:** 2026-12-11
**Mục tiêu thời gian:** 2–3 tuần (khối lượng tương đương ~1 năm làm thủ công)

## Mục tiêu
- SoC đầy đủ: CPU, bus, ngoại vi, bộ tăng tốc SHA-256.
- Nạp và chạy trên FPGA.
- Làm physical design đến GDSII.
- Ứng dụng mức cao: xác thực / chống giả mạo luồng video (không chỉ text).

## Kiến trúc (cập nhật 2026-12-11, đề xuất v2)
- **Board:** DE2-115 (Cyclone IV E EP4CE115, 114k LE, 128 MB SDRAM, Gigabit Ethernet ×2, khe SD, VGA).
- **CPU:** Ibex RV32IMC (lowRISC) + bridge OBI→AXI.
- **Bus:** AXI4 32-bit + AXI4-Stream + APB (D12).
- **Bộ nhớ:** BootROM/SRAM on-chip (M9K) + SDRAM controller 128 MB.
- **Ngoại vi:** UART, GPIO, Timer, SPI, PLIC/CLINT, DMA, GbE MAC + UDP offload, SD host, VGA controller (có overlay).
- **Accelerator:** cụm SHA-256 (4–8 lõi trên FPGA) + HMAC + Merkle scheduler, nhận stream trực tiếp từ MAC.
- **Ứng dụng:** PC stream video raw qua UDP → SoC băm từng frame (hash chain + HMAC) → hiển thị VGA với overlay VERIFIED/TAMPERED và gửi kết quả về PC.
- **Hai cấu hình:** FPGA (đầy đủ) và ASIC (Ibex + bus + SHA cluster + DMA + SRAM + UART/SPI/QSPI).
- **Toolchain:** Quartus Prime Lite 24.1 (Cyclone IV, ~/altera_lite/24.1std) + Questa Starter, Verilator, Icarus, cocotb, Yosys + slang, SBY, OpenLane2 2.3.10 (Nix) + PDK sky130A, riscv-none-elf-gcc 15.2, Spike.
- **FPGA pin map:** `fpga/de2-115/DE2_115_pins.qsf` (+ `.csv`), 518 tín hiệu trích từ manual v2.3; blink test compile OK.
- **Đề xuất hiện hành:** `docs/proposal/de_xuat_do_an_v2.docx`.

## Trạng thái hiện tại
- [x] Brainstorm (session 01)
- [x] Chốt D1–D9 (DE2-115, OpenLane2, Ibex, SV, ĐATN nghiên cứu, video qua Ethernet, GbE và SD có sẵn trên board)
- [x] Thư mục tài liệu `docs/references/` (standards, manual DE0-Nano, AXI, APB)
- [x] Đề xuất v2
- [x] Chốt D10–D12 (định dạng dữ liệu, app PC, bus)
- [x] Chốt D13 (SKY130), tải và đối chiếu manual DE2-115
- [ ] Q10 (hạn nộp, template báo cáo)
- [x] Cài cocotb, OpenLane2 (Python), PDK SKY130 · [x] bộ tool OpenLane qua Nix (smoke test PASS)
- [x] Spec v0.1 (`docs/spec/soc_spec.md`)
