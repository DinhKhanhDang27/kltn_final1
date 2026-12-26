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
- **Board:** DE0-Nano (Cyclone IV E EP4CE22F17C6, 22 320 LE, 66 M9K, SDRAM 32 MB, 8 LED, 4 DIP, 2 nút; không có UART/Ethernet/VGA/SD) (D107, 2026-12-21). Nạp và quan sát qua JTAG (USB-Blaster có sẵn trên board).
- **CPU:** Ibex RV32IMC (lowRISC) + bridge OBI→AXI.
- **Bus:** AXI4 32-bit + AXI4-Stream + APB (D12).
- **Bộ nhớ:** BootROM/SRAM on-chip (M9K) + SDRAM controller 128 MB.
- **Ngoại vi (D14):** A (bắt buộc): UART, GPIO, Timer/CLINT, PLIC, SDRAM ctrl, DMA, GbE MAC + UDP, SYSCTRL. B (làm sau): VGA, SD, SPI. C (nâng cấp): ENET1, camera, flash, EEPROM, LCD… D: không dùng.
- **Accelerator:** chỉ SHA-256 (D15). Cụm SHA-256 (4 lõi trên FPGA) + HMAC keyring (tính sẵn ipad/opad), nhận stream trực tiếp từ MAC. So sánh với SHA-256 phần mềm trên Ibex.
- **Giao diện:** menu CLI Python trên PC (D16), nguồn dữ liệu gồm cả webcam 720p30 (D17).
- **Ứng dụng:** PC stream video raw qua UDP → SoC băm từng frame (hash chain + HMAC) → hiển thị VGA với overlay VERIFIED/TAMPERED và gửi kết quả về PC.
- **Hai cấu hình:** FPGA (đầy đủ) và ASIC (Ibex + bus + SHA cluster + DMA + SRAM + UART/SPI/QSPI).
- **Toolchain:** Quartus Prime Lite 24.1 (Cyclone IV, ~/altera_lite/24.1std) + Questa Starter, Verilator, Icarus, cocotb, Yosys + slang, SBY, OpenLane2 2.3.10 (Nix) + PDK sky130A, riscv-none-elf-gcc 15.2, Spike, sv2v 0.0.13 (~/tools/sv2v).
- **FPGA pin map:** `fpga/de0-nano/DE0_Nano_pins.qsf`, trích từ manual DE0-Nano v1.9 và khớp dự án cũ đã chạy trên kit.
- **Đề xuất hiện hành:** `docs/proposal/de_xuat_do_an_v3.docx` (chưa cập nhật D14–D17). **Spec hiện hành:** `docs/system/soc_spec.md` (BLK-SOC-001 v0.5) và `docs/system/boot_spec.md`.

## Trạng thái hiện tại
- [x] **Phiên 11 (2026-12-25): kiểm chứng mức IP chuyển sang UVM (D115).** 17 IP có `dv/<ip>/verif/uvm/` và `<ip>_testplan.csv`; suite `full` trên Vivado xsim 2023.2 đạt 570/570. Test mức SoC `top_fpga` vẫn là cocotb. Giới hạn: `docs/uvm_bug_report.md`.
- [x] **Phiên 10 (2026-12-22): SoC chạy trên board DE0-Nano.** Cầu JTAG → AXI `dmi_axi` (D109, D110) + `jtag_tool.py`; Quartus 21 807 LE (98 %), 40 MHz đạt; nạp selftest qua JTAG → SELFTEST PASS trên board (`results/board/`). Suite full PASS, PDF spec đã sinh lại; còn dựng lại DOCX/PDF hướng dẫn (xem `notes/sessions/2026-12-22_session10.md`).
- [ ] **D107 (2026-12-21): đổi sang DE0-Nano.** Đã đổi tên/đường dẫn, bảng chân, `chip_de0nano`, device EP4CE22F17C6 và text các spec. Chưa chạy lint/sim/Quartus (máy thiếu toolchain); số đo cũ ghi rõ là của EP4CE115. Còn: cầu `dmi_axi` + `jtag_tool.py` (D108), giảm SRAM firmware xuống 16 KB, tổng hợp lại, sinh lại hình/PDF. Ethernet/VGA/SD không có trên DE0-Nano.
- [x] Brainstorm (session 01)
- [x] Chốt D1–D9 (board, OpenLane2, Ibex, SV, ĐATN nghiên cứu, video qua Ethernet; board đã đổi sang DE0-Nano ở D107)
- [x] Thư mục tài liệu `docs/references/` (standards, manual DE0-Nano, AXI, APB)
- [x] Đề xuất v2
- [x] Chốt D10–D12 (định dạng dữ liệu, app PC, bus)
- [x] Chốt D13 (SKY130), tải và đối chiếu manual board
- [ ] Q10 (hạn nộp, template báo cáo)
- [x] Cài cocotb, OpenLane2 (Python), PDK SKY130 · [x] bộ tool OpenLane qua Nix (smoke test PASS)
- [x] Spec v0.1 (`docs/spec/soc_spec.md`)
- [x] Quartus Prime Lite 24.1 + bảng chân board (nay DE0-Nano)
- [x] Chốt D14–D17 (ngoại vi, chỉ SHA-256, menu CLI, webcam)
- [x] Spec v0.2
- [x] Tài liệu SHA-256: test vector NIST CAVP, SHAVS, RFC 4231, SP 800-107; mã nguồn mở tham khảo (secworks, OpenTitan HMAC) kèm SPEC.md
- [x] `rtl/sha/sha256_core.sv` + testbench cocotb `tb/sha/` (PASS NIST/RFC/random), tổng hợp Quartus: 2254 LE, 86,6 MHz
- [x] `sha256_padder` + `sha256_engine` (AXIS): 65 cycle/block, 4065 LE, 87,6 MHz. So sánh cùng quy trình (sv2v → Quartus) với OpenTitan: thông lượng +38%, LE +31%
- [x] D18: tối ưu engine (session 02): DB=1 2987 LE / 88,7 MHz / 65 cycle (−26,5% LE so với bản cũ; so với OpenTitan −4% LE, +40% thông lượng); DB=0 2462 LE / 81 cycle. Mutation 9/9.
- [x] D19: crossbar dùng pulp-platform/axi, SDRAM controller tự viết
- [x] Ibex hello world (Simple System, Verilator) · SHA-256 phần mềm trên Ibex (D20): 6355 cycle/block (small -O2) → engine nhanh hơn 97,8×; tốt nhất 4207 (maxperf+Zbb -O3) → 64,7×
- [x] P0 hạ tầng (D22–D25): rtl/<ip>/ (nay; trước D105 là hw/ip/<ip>/), manifest + ipgen, Emacs AUTO, lint 4 bước, Makefile + simflow, tools/versions.yml, results/, hook; sha256 đổi tên theo lowRISC, chạy lại toàn bộ kiểm chứng PASS
- [x] SPEC theo template + PDF: secworks, OpenTitan, Ibex; template BLK cho IP của đồ án (D29)
- [x] IP sha256 gộp (D30) + SPEC BLK-SHA256-001 (PDF), 16/16 mutant; spec AMBA đúng bản (D31)
- [x] Generator thanh ghi (D33, D38): reggen + apb_pkg, nối ipgen, mutation 15/15 mutant, test RTL chạy trên mọi regs.yml thật
- [x] Chế độ RAW của engine (D39): `msg_nopad_i`, SPEC BLK-SHA256-001 v1.1, mutation 20/20
- [x] `prim_fifo_sync` (D39): FIFO FWFT, 15/15 test × 3 cấu hình, 12/12 mutant, 32×1024 = 4 M9K / 73 LE / 155,6 MHz
- [x] sha256_cluster P3 (D35, D39, D40): thanh ghi 30 cái (reggen), package, SPEC BLK-SHA256CL-001 v0.1 (chưa có RTL)
- [x] Duyệt kế hoạch P4 (D41, phiên 04): job đẩy ở đầu message, độ dài in-band (FIFO vào 36 bit), FIFO CPU mang siêu dữ liệu, PERF_BLOCKS tính trong lane, hoãn lệnh key; SPEC BLK-SHA256CL-001 v0.2
- [x] sha256_cluster P4 (D41, D42): RTL ingress/lane/keyring/collect/top, lint sạch, bench thăm dò 7 test PASS (Icarus + Verilator); SPEC BLK-SHA256CL-001 v0.3
- **Thứ tự làm (D44):** RTL → DV → tổng hợp FPGA chạy được trên DE0-Nano → xong hết mới làm physical design (GDSII).
- [x] sha256_cluster P5–P6 (D42, D43): 22 test × 8 tổ hợp PASS, mutation 28/28, thông lượng n4 3,806×; Quartus n4 = 27 086 LE (23,7%, **không đạt** ≤ 15%), 29 M9K, 70,6 MHz; SPEC BLK-SHA256CL-001 v0.4; spec SoC v0.3
- [x] D45, D46 (phiên 05): REQ-PPA-001 nới ≤ 25% (n4 = 26 893 LE = 23,5%, 29 M9K, 70,82 MHz, đạt); bỏ hoãn lệnh key; full 22/22 × 8 tổ hợp PASS, mutation 29/29; SPEC BLK-SHA256CL-001 v0.5
- [x] D47: đưa SYSDBG (riscv-dbg + JTAG ảo qua USB-Blaster) vào phạm vi SoC FPGA · D48: mutation dừng ở test FAIL đầu · quy tắc 12 CLAUDE.md (test lỗi chạy lại đúng nhóm)
- [x] 5 ngoại vi gộp vào `main` (phiên 05): UART, GPIO, TIMER, SYSCTRL (mutation 100%) và SYSDBG draft; chưa tổng hợp Quartus, chưa chạy lại `full` sau gộp
- [x] D56–D59, D77–D80: tên `*_wrapper`, vendor hay tự viết, một SoC cho FPGA và ASIC, bỏ flash NOR, hai mạng bus AXI + APB, debug bằng cầu JTAG → AXI master
- [x] Hai spec (D81, 2026-12-15): `docs/system/soc_spec.md` (BLK-SOC-001) và `docs/system/boot_spec.md` (BLK-BOOT-001), có PDF; chưa có RTL SoC nên chưa có kết quả mức SoC
- [x] Phiên 05 phần 4 (2026-12-15): gỡ `hw_re` giả, `full` + mutation 124/124 và Quartus cho 5 IP; công cụ `util/diagram` (D82, quy tắc 13) + 23 hình sinh từ mã; spec SoC v0.6, boot v0.2 có hình (chưa commit)
- [x] Phiên 05 phần 5 (2026-12-15): D83 (tên `axi_interconnect`, `apb_interconnect`); 33/33 mutant `util/diagram`; `make check lint` sạch; commit phần 4 thành 6 nhóm (`d5386e2`…`d9385a6`)
- [x] Phiên 06 (2026-12-15): D84–D91 (Ibex + cầu OBI→AXI tự viết, crossbar tự viết cấu hình hóa, bỏ PLIC/CLINT dùng `intmap` vào `irq_fast_i`, TIMER ghép 64 bit, SYSCTRL `rst_cpu_no`, bit reset của cầu JTAG, DMA làm trước); spec SoC v0.8 + PDF
- [x] Phiên 06 phần 2: D92–D97, spec SoC v0.9, `cocotbext-axi` 0.1.28; **làm FPGA trước, ASIC hoãn** (`notes/asic_deferred.md`)
- [x] Phiên 07 (2026-12-15): `prim_arb_rr`, `axi_xbar`, `axi_apb_bridge`, `dma`, TIMER 64 bit, SYSCTRL `rst_cpu_no`, `intmap`, `obi_axi_bridge`, `ibex_wrapper` (D98, D99); chi tiết ở `notes/sessions/2026-12-15_session07.md`
- [x] Phiên 08 (2026-12-19): D100–D105: Ibex tổng hợp được, `top_fpga` + `chip_de0nano`, `axi_mem`, firmware bootloader + selftest, test SoC 6/6 và mutation 11/11, Quartus 39 670 LE / 111 M9K / 43,9 MHz ở 40 MHz, cây thư mục mới `rtl/ dv/ docs/`. Chi tiết `notes/sessions/2026-12-19_session08.md`
- [ ] **Việc tiếp theo:** SPEC `top_fpga`/`chip_de0nano`; cập nhật hướng dẫn nạp với số liệu thật; nạp board thật (udev USB-Blaster, cáp UART); sau đó giai đoạn 2: SDRAM, MAC+UDP, VGA, SD, ứng dụng video
- [ ] IP kế tiếp theo D44 (sau lần chạy board đầu): vendor `pulp-platform/axi` → DMA → SDRAM controller → MAC+UDP → VGA/SD
