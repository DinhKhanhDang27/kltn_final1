---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "SoC (top_fpga / top_asic)"
subtitle: "SoC RISC-V + bộ tăng tốc SHA-256: hai mạng bus AXI4 và APB, ngoại vi, khởi động và debug; một thiết kế cho FPGA DE0-Nano và ASIC SKY130"
doc_id: "BLK-SOC-001"
version: "0.11"
date: "2026-12-22"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "top_fpga (đã có RTL), top_asic (chưa có)"
ip_version: "top_fpga 0.1.0"
ip_status: "draft"
manifest: "rtl/top_fpga/top_fpga.yml (top_asic chưa có; D59)"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-11"
    author: "Phạm Chí Đạt"
    change: "Spec SoC đầu tiên (docs/spec/soc_spec.md): clock, bus, memory map, SHA-256, DMA, MAC"
  - version: "0.2"
    date: "2026-12-11"
    author: "Phạm Chí Đạt"
    change: "Chỉ SHA-256 (D15); phân loại ngoại vi A/B/C/D (D14); menu CLI và webcam (D16, D17); phương pháp đánh giá hiệu năng"
  - version: "0.3"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Cụm SHA-256 theo thiết kế đã cài (D27, D32, D34–D42); thanh ghi cluster ở APB (D33, D43); tuser mới (D39); chốt các TBD theo D26–D28"
  - version: "0.4"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Thêm SYSDBG, SYSCTRL kèm bộ điều khiển reset, watchdog bark/bite, UART kiểu OpenTitan; tín hiệu liên khối; cấu trúc thư mục theo IP (D47–D55)"
  - version: "0.5"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Chuyển sang khung BLK_TEMPLATE (BLK-SOC-001) và sinh PDF; chuyển file sang docs/system/soc_spec.md; cập nhật theo D56–D59, D77–D80: một SoC cho FPGA và ASIC, bỏ flash NOR, hai mạng bus AXI và APB, debug bằng cầu JTAG sang AXI master (không còn Debug Module); bỏ chi tiết SHA và thanh ghi đã có trong SPEC của từng IP; sửa viện dẫn AXI theo D31 (Issue H.c) và mô tả khóa HMAC theo D46"
  - version: "0.6"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Thay sơ đồ ký tự bằng bốn hình sinh từ mã (util/diagram, D82): kiến trúc SoC, ba đường vào cluster, ngắt, reset; cầu JTAG nối chân ngoài; xóa TBD-SOC-008"
  - version: "0.7"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Đổi tên mạng bus theo D83: axi_xbar_wrapper → axi_interconnect_wrapper, apb_subsystem_wrapper → apb_interconnect_wrapper"
  - version: "0.8"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Theo D84–D89: Ibex vendor + cầu OBI→AXI tự viết; crossbar AXI tự viết (không vendor pulp axi); bỏ CLINT và PLIC, thay bằng IP intmap (gom ngắt vào irq_fast_i, D90) và ngắt phần mềm, irq_timer_i từ TIMER ghép 64 bit (D91); crossbar cấu hình hóa bằng tham số (D90); tách apb_interconnect_wrapper (chỉ cầu và bộ giải mã, ngoại vi và intmap ở top); cầu JTAG có bit yêu cầu reset nối SYSCTRL; SYSCTRL thêm giữ CPU ở reset (rst_cpu_no); làm DMA trước lần chạy board đầu"
  - version: "0.9"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Theo D92–D96: bit reset của cầu JTAG là xung tự xóa; crossbar axi_xbar phân xử round-robin và quy tắc một slave mỗi hướng cho mỗi master; DMA tối giản (một kênh, MEM2STREAM, không SG); thanh ghi DMA ở S4 qua cầu AXI→APB và reggen; làm FPGA trước, mọi mục chỉ dành cho ASIC đánh dấu hoãn (D97, notes/asic_deferred.md)"
  - version: "0.10"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Cập nhật theo RTL thực tế sau D100–D105: axi_xbar, axi_mem, dma, intmap, timer 64 bit, sysctrl rst_cpu_no, ibex_wrapper, top_fpga và chip_de0nano đã có (BLK-TOPFPGA-001, BLK-CHIPDE0NANO-001); ghi kết quả thật mức SoC: 6 test Verilator PASS, mutation top_fpga 11/11, Quartus toàn SoC 39 670 LE, 111 M9K, Fmax 43,87 MHz ở clk_sys 40 MHz; khối chưa có (SDRAM, MAC + UDP, VGA, SD, SPI0, cầu JTAG → AXI, top_asic) giữ nguyên"
  - version: "0.11"
    date: "2026-12-22"
    author: "Phạm Chí Đạt"
    change: "Cầu JTAG → AXI có RTL (D109): sysdbg_dtm + dmi_axi (tập con SBA của Debug Spec 0.13.2, chỉ 32 bit) ở master M3, ndmreset tới SYSCTRL, sld_virtual_jtag ở chip_de0nano (D110); console JTAG là bộ đệm vòng trong SRAM; nạp và đọc bằng sw/pc_app/jtag_tool.py"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, tích hợp, kiểm chứng và physical design của toàn SoC. Tài liệu này chỉ mô tả mức hệ thống; chi tiết từng khối nằm ở SPEC của khối đó và được trỏ tới, không chép lại.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mỗi yêu cầu bắt buộc có mã `REQ-<NHÓM>-NNN` cố định và một phương pháp kiểm chứng.

**Mã định danh dùng trong tài liệu:** `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST` test · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái (v0.11, 2026-12-22):** các IP đã có RTL và đã gộp vào `main`: `sha256`, `sha256_cluster`, `uart`, `gpio`, `timer` (có chế độ 64 bit, D91), `sysctrl` (có `rst_cpu_no`, D87), `sysdbg` (`sysdbg_dtm`, `sysdbg_vjtag_altera`), `dmi_axi` (cầu DMI → AXI, D109), `axi_xbar`, `axi_mem` (BootROM, SRAM), `axi_apb_bridge`, `obi_axi_bridge`, `ibex_wrapper` (Ibex vendor `small`), `dma` (một kênh `MEM2STREAM`, D94), `intmap`, và hai top: `top_fpga` (lõi SoC) và `chip_de0nano` (PLL 50 → 40 MHz, chân board). **Chưa có RTL:** `top_asic`, `chip_sky130`, SDRAM controller, MAC + UDP, VGA, SD, SPI0, TAP 5 chân cho ASIC (hoãn). Slave S2 (SDRAM) là `axi_null_slave` giữ chỗ; slot APB 3, 4, 5 là chỗ giữ. Master M3 là cầu JTAG → AXI (`sysdbg_dtm` + `dmi_axi`), đã kiểm chứng bằng mô phỏng mức SoC (TEST-TJ1, TJ2 của BLK-TOPFPGA-001). **Kết quả thật mức SoC (mục "Kết quả" của phần kiểm chứng):** 6 test Verilator PASS (TS1…TS6), mutation `top_fpga` 11/11 mutant không tương đương bị bắt, Quartus toàn SoC 39 670 LE, 111 M9K, Fmax 43,87 MHz ở `clk_sys` 40 MHz. **Trên board DE0-Nano (2026-12-22):** `soc_40_dev` 21 807 LE, 51 M9K, Fmax 47,1 MHz, selftest nạp qua JTAG `SELFTEST PASS` (`results/board/`); số 39 670 LE ở trên là của EP4CE115 trước D107. Ngắt UART/GPIO, watchdog, SDRAM, công suất chưa kiểm hoặc chưa đo.

**Phạm vi hiện tại (D97):** làm FPGA DE0-Nano trước cho tới khi SoC chạy trên board. Mọi mục chỉ dành cho ASIC (`top_asic`, `chip_sky130`, CFG-ASIC, TAP JTAG 5 chân, REQ-SEC-001, khởi động SPI, macro SRAM, physical design, scan, power intent) giữ trong tài liệu làm định hướng nhưng **hoãn (D97)**, không phải điều kiện hoàn thành của phiên bản FPGA; danh sách đầy đủ ở `notes/asic_deferred.md`. Quy tắc RTL ASIC-friendly (REQ-CFG-002) vẫn bắt buộc.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

SoC nhận dữ liệu (video từ PC qua Gigabit Ethernet, file, văn bản, hoặc từ SDRAM/thẻ SD), băm SHA-256 và HMAC-SHA256 bằng bộ tăng tốc phần cứng, kiểm tra tính toàn vẹn của luồng video theo từng frame (hash chain + HMAC), rồi trả kết quả về PC và hiển thị. Cùng một thiết kế chạy trên FPGA DE0-Nano và đi tiếp tới GDSII trên SKY130 (D59).

Mục tiêu (từ đề xuất và D15–D17):
1. Băm SHA-256/HMAC với thông lượng vượt băng thông Gigabit Ethernet (≥ 125 MB/s).
2. Xác thực toàn vẹn luồng video theo từng frame; phát hiện frame bị sửa, chèn, xóa hoặc đảo thứ tự.
3. Chạy được trên FPGA DE0-Nano và đi đến GDSII (SKY130) bằng cùng một thiết kế (D59).
4. Định lượng lợi ích so với SHA-256 phần mềm trên chính Ibex và so với các nền tảng khác bằng chỉ số chuẩn hóa (D15).
5. Xử lý nguồn video sống (webcam 720p30 của PC), không chỉ file có sẵn (D17).

**Bao gồm:** CPU Ibex RV32IMC, hai mạng bus (AXI4 crossbar và APB), BootROM, SRAM, SDRAM controller, DMA, GbE MAC + UDP offload, VGA, thẻ SD, UART, GPIO, TIMER và watchdog, SYSCTRL (reset, nhận dạng), INTMAP (gom ngắt), cầu JTAG → AXI (debug), cụm SHA-256, phần mềm bootloader và firmware chính, ứng dụng PC.

**Không bao gồm:** chi tiết quy phạm của từng IP (thuộc SPEC của IP, REF-008), quy trình khởi động chi tiết (thuộc `docs/system/boot_spec.md`, BLK-BOOT-001), ngoại vi board mức C và D của D14 (ENET1, camera, flash, EEPROM, LCD, USB, PS/2... không có trong RTL v1).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Secure Video Provenance SoC, một thiết kế với hai cấu hình đích `top_fpga` và `top_asic` (D59) |
| Công nghệ / thư viện | FPGA: Intel Cyclone IV E EP4CE22F17C6 trên board DE0-Nano (D7), Quartus Prime Lite 24.1. ASIC: SKY130 `sky130_fd_sc_hd` (D13), OpenLane2 |
| Chế độ hoạt động và tải | Luồng chính: nhận 720p30 RGB565 (≈ 55 MB/s) hoặc 1080p30 YUV420 (≈ 93 MB/s) qua UDP; băm theo đoạn 4 KB trên `NumCores` engine |
| Bối cảnh bảo mật / đặc quyền | Khóa HMAC nằm trong keyring phần cứng, không đọc ngược được (D34). Ibex chạy firmware tin cậy (một đặc quyền). Cổng JTAG → AXI đọc/ghi được bus nên là bề mặt tấn công (mục 18) |
| Phụ thuộc bên ngoài | Ibex (`vendor/ibex`, lowRISC); crossbar AXI tự viết (D85, không vendor); PC với Python + OpenCV (D11); PHY Ethernet 88E1111 trên board |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | CPU Ibex RV32IMC (`small`, D26) + ROM/SRAM, chạy firmware bare-metal | Bắt buộc | Mọi cấu hình | REQ-BUS-003, REQ-MEM-001 |
| FEAT-002 | Hai mạng bus: AXI4 crossbar và APB sau cầu AXI→APB | Bắt buộc | Mọi cấu hình | REQ-BUS-001, REQ-BUS-002 |
| FEAT-003 | Cụm SHA-256: FILE, VIDEO theo đoạn 4 KB, HMAC với keyring | Bắt buộc | `NumCores` 4 (FPGA) hoặc 2 (ASIC) | REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-004 |
| FEAT-004 | Ba đường vào cluster: MAC trực tiếp (A), DMA từ SDRAM (B), CPU (C) | A: FPGA; B: FPGA; C: mọi cấu hình | Theo bảng cấu hình | REQ-FUNC-001, REQ-PERF-001 |
| FEAT-005 | GbE MAC + UDP offload, ARP bằng phần cứng | Bắt buộc cho luồng video | Chỉ FPGA | REQ-FUNC-003, REQ-PERF-002 |
| FEAT-006 | DMA scatter-gather (MEM2MEM, MEM2STREAM, STREAM2MEM) | Bắt buộc | Mọi cấu hình (4 kênh FPGA, 2 kênh ASIC) | REQ-BUS-001 |
| FEAT-007 | SDRAM controller 128 MB, VGA 720p, SD host | SDRAM bắt buộc; VGA, SD mức B (D14) | Chỉ FPGA | REQ-MEM-001 |
| FEAT-008 | UART0, GPIO, TIMER + watchdog, SYSCTRL, INTMAP | Bắt buộc (SPI0 mức B) | Mọi cấu hình | REQ-IRQ-001, REQ-RST-001 |
| FEAT-009 | Debug bằng cầu JTAG → AXI master (5 chân JTAG), nạp chương trình qua JTAG | Bắt buộc | Mọi cấu hình (TAP khác nhau, D80) | REQ-DBG-001, REQ-DBG-002 |
| FEAT-010 | Khởi động bằng ROM + UART, ứng dụng nhúng tùy chọn | Bắt buộc | Mọi cấu hình (nguồn ảnh khác nhau) | REQ-BOOT-001 |
| FEAT-011 | Ứng dụng PC: menu CLI, SIGN/VERIFY/FILE, webcam | Bắt buộc | Chỉ FPGA | REQ-FUNC-003 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-003, FEAT-004 | Chữ ký tính toàn vẹn video theo thời gian thực (camera giám sát, chứng cứ số) | Băm kịp tốc độ đường truyền, kết quả đúng thứ tự frame | 720p30 ≈ 55 MB/s; 1080p30 ≈ 93 MB/s | Chậm hơn nguồn thì mất frame hoặc phải đệm; sai thứ tự thì hash chain sai | REQ-PERF-001, REQ-PERF-002 | D10, D27, D37 |
| FEAT-003 | Xác minh video có bị sửa, chèn hoặc xóa frame | Hash chain + HMAC, khóa không lộ | `tag = HMAC(K, C_n ‖ n)` | Khóa lộ ra phần mềm thì kẻ tấn công ký giả | REQ-FUNC-003, REQ-FUNC-004 | D34, D32 |
| FEAT-001, FEAT-010 | Chạy được chương trình, nạp lại không cần tổng hợp | ROM + UART bootloader | nạp ảnh qua UART 115200 | Mỗi lần sửa firmware phải tổng hợp lại bitstream | REQ-BOOT-001 | D77 |
| FEAT-009 | Bring-up và debug chip/FPGA | Đọc/ghi bus qua JTAG | đọc một word thanh ghi | Chip treo thì không quan sát được | REQ-DBG-001 | D79, D80 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | AMBA AXI and ACE Protocol Spec IHI0022 **Issue H.c**; `docs/references/specs/IHI0022Hc_amba_axi_ace_protocol_spec.pdf` | AXI4, AXI4-Lite (crossbar, DMA, cầu) | D31: Issue J và L không còn mô tả AXI4 nên không dùng làm căn cứ |
| REF-002 | AMBA APB Protocol Spec IHI0024 Issue E; `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | APB4 (`PSTRB`, `PSLVERR`) | Mọi ngoại vi APB |
| REF-003 | AMBA AXI4-Stream IHI0051 Issue B; `docs/references/specs/IHI0051B_amba_axi_stream_protocol_spec.pdf` | Đường dữ liệu MAC/DMA → cluster | D31 |
| REF-004 | NIST FIPS 180-4 (SHA-256); FIPS 198-1 và RFC 2104, RFC 4231 (HMAC) | Thuật toán băm và HMAC | Chi tiết ở BLK-SHA256-001, BLK-SHA256CL-001 |
| REF-005 | RFC 768 (UDP) | Checksum 0 nghĩa là không tính (D28) | Giao thức PC ↔ board (mục 9.2) |
| REF-006 | RISC-V Debug Specification 0.13.2; `docs/references/specs/riscv-debug-spec-0.13.2.pdf` | Chỉ phần DTM (cầu JTAG, D80) | Không còn dùng Debug Module |
| REF-007 | Ibex Reference Guide và RTL (`vendor/ibex`, `SPEC.md`) | Cấu hình `small`, giao diện OBI, ngắt | Ibex là mã vendor, đã có SPEC (VND) |
| REF-008 | SPEC của từng IP: `docs/ip/<ip>/<ip>_spec.md` (BLK-SHA256-001, BLK-SHA256CL-001, BLK-UART-001, BLK-GPIO-001, BLK-TIMER-001, BLK-SYSCTRL-001, BLK-SYSDBG-001) | Hành vi, thanh ghi, kiểm chứng của từng khối | Nguồn sự thật cho khối đó |
| REF-009 | Terasic DE0-Nano User Manual v1.9; `docs/references/manuals/DE0-Nano_User_Manual_v1.9.pdf` | Chân board, JTAG, clock, bộ nhớ | Bảng chân: `fpga/de0-nano/DE0_Nano_pins.qsf` |
| REF-010 | Boot spec `docs/system/boot_spec.md` (BLK-BOOT-001) | Khởi động | Cùng bộ tài liệu |

Chưa có trong repo (TBD-SOC-001): RISC-V Unprivileged và Privileged ISA (RV32IMC), tài liệu Intel Cyclone IV Device Handbook (nợ cũ trong `docs/references/README.md`).

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (đúng phiên bản đã khai báo ở REF-001 đến REF-006) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng mức SoC và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22). SPEC của từng IP quy định hành vi của IP đó; khi khác nhau, IP SPEC thắng ở mức khối, tài liệu này thắng ở mức tích hợp, và mâu thuẫn được giải bằng một quyết định.
4. Danh sách file, tham số, clock, reset, giao tiếp của một IP: manifest `rtl/<ip>/<ip>.yml` (D24). Của SoC: manifest `top_*` (`rtl/top_fpga/top_fpga.yml` đã có cho tham số, clock, reset, giao tiếp; `top_asic` chưa có).
5. Thanh ghi: `rtl/<ip>/<ip>_regs.yml` (D25) của từng IP. Tài liệu này không khai báo offset, trường hay giá trị reset của thanh ghi.
6. **Bản đồ địa chỉ và bảng ngắt** hiện viết tay trong tài liệu này (mục 11.1). Theo CLAUDE.md quy tắc 2 chúng phải sinh từ `top_*.yml`; `top_fpga.yml` hiện chưa khai báo bản đồ địa chỉ (đang nằm cứng trong `top_fpga.sv`) nên đây vẫn là ngoại lệ tạm (TBD-SOC-002).
7. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4 | IHI0022 Issue H.c | Crossbar `axi_xbar` tự viết (D85); Ibex qua cầu OBI→AXI tự viết (D84) | ID master 4 bit, ID slave 6 bit, burst INCR | Đã có RTL và chạy mô phỏng mức SoC; chưa có formal; chưa đối chiếu từng điều khoản |
| AMBA APB4 | IHI0024 Issue E | Cầu AXI→APB (requester), mọi ngoại vi là completer | `PSTRB`, `PSLVERR`; không dùng `PPROT` đặc quyền | UART có địa chỉ ngoài cửa sổ lặp lại, không báo `PSLVERR` (D62) |
| AMBA AXI4-Stream | IHI0051 Issue B | MAC/DMA là nguồn, cluster là sink | `tuser` 53 bit theo mục 9.1 | Không có |

# Yêu cầu và truy vết

Các nhóm: `FUNC` chức năng hệ thống · `BUS` bus · `MEM` bản đồ bộ nhớ · `CLK`/`RST` clock, reset · `IRQ` ngắt · `PERF` hiệu năng · `CFG` cấu hình · `DBG` debug · `BOOT` khởi động · `PPA` diện tích/tần số · `SEC` bảo mật · `VER` kiểm chứng.

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | SoC **PHẢI** trả SHA-256 và HMAC-SHA256 đúng chuẩn cho message FILE (khớp `sha256sum` và `hmac` của Python) qua cả ba đường vào: MAC (A), DMA (B), CPU (C) | REF-004; D10, D37 | FPGA: A, B, C; ASIC: C | TEST-SOC-005, TEST-SOC-006 |
| REQ-FUNC-002 | Message VIDEO **PHẢI** được chia đoạn 4 KB và băm theo Merkle hai tầng; digest frame **PHẢI** khớp mô hình tham chiếu (leaf `"SVPL" ‖ i ‖ đoạn`, root `"SVPN" ‖ frame_id ‖ n ‖ leaves`) | D27, D32 | `NumCores` ≥ 1 | TEST-SOC-007 |
| REQ-FUNC-003 | Hệ thống **PHẢI** hỗ trợ ba kịch bản PC ↔ board: SIGN (sinh `D_i`, `C_i`, `tag`), VERIFY (so với manifest, báo VERIFIED hoặc TAMPERED hoặc LOST), FILE; chèn, xóa, sửa hoặc đảo frame **PHẢI** làm chuỗi `C_i` lệch từ frame đó | D10, D16, D17; mục 9, mục 10 | FPGA | TEST-SOC-007 |
| REQ-FUNC-004 | Khóa HMAC **PHẢI KHÔNG** đi ra khỏi keyring sau khi nạp: không có đường đọc ngược khóa hoặc trạng thái ipad/opad qua bus, JTAG hay thanh ghi | D34, D39; BLK-SHA256CL-001 | Mọi cấu hình | TEST-SOC-011, kiểm tra thiết kế |
| REQ-FUNC-005 | Kết quả (digest, chain, tag, trạng thái) **PHẢI** được trả về PC bằng gói `RESULT` (mục 9.3) | D8; mục 9.3 | FPGA | TEST-SOC-007 |
| REQ-BUS-001 | Hệ thống **PHẢI** có một AXI4 crossbar tự viết, 32 bit dữ liệu, 32 bit địa chỉ, cấu hình hóa hoàn toàn bằng tham số elaborate (`XbarNumMasters`, `XbarNumSlaves`, `XbarIdWidth`, `XbarBurstEn`, `XbarMaxOutstanding`, mục 7); mọi tổ hợp tham số hợp lệ **PHẢI** hoạt động đúng, tổ hợp không hợp lệ **PHẢI** bị từ chối lúc elaborate; cấu hình mặc định nối bốn master (M0 Ibex lệnh, M1 Ibex dữ liệu, M2 DMA, M3 cầu JTAG→AXI) với các slave theo bản đồ (mục 11.1), ID 4 bit; phân xử round-robin trên mỗi slave (AW, AR riêng), R khóa tới `rlast`; mỗi master chỉ có giao dịch outstanding tới một slave cho mỗi hướng (D93); địa chỉ không thuộc slave nào **PHẢI** trả `DECERR`, `len > 0` khi `XbarBurstEn = 0` **PHẢI** trả `SLVERR` | REF-001; D12, D31, D85, D90, D93 | Mọi cấu hình (master/slave vắng mặt theo CFG) | TEST-SOC-001, TEST-SOC-012 |
| REQ-BUS-002 | Ngoại vi **PHẢI** nằm sau mạng APB4 (cầu AXI→APB, bộ giải mã theo offset mục 11.1), mỗi ngoại vi một cửa sổ 4 KB; `PSLVERR` được trả về master dưới dạng `SLVERR` | REF-002; D12, D33 | Mọi cấu hình | TEST-SOC-001, TEST-SOC-002 |
| REQ-BUS-003 | Cổng lệnh của Ibex **PHẢI** đi qua crossbar như master M0 (chỉ đọc); không có đường tắt cố định tới ROM/SRAM trừ khi thêm sau bằng quyết định | D78 (thay D28 mục 3) | Mọi cấu hình | TEST-SOC-001 |
| REQ-BUS-004 | Đường dữ liệu tới cluster **PHẢI** là AXI4-Stream 32 bit với `tkeep` dồn trái và `tuser` 53 bit lấy ở beat đầu theo mục 9.1; nối trực tiếp, không qua crossbar | REF-003; D37, D39 | Mọi cấu hình có nguồn AXIS | TEST-SOC-005, TEST-SOC-006 |
| REQ-MEM-001 | Bản đồ địa chỉ (mục 11.1) **PHẢI** giống nhau trên FPGA và ASIC; thiết bị không có trong cấu hình **PHẢI** không được ánh xạ (truy cập trả `DECERR`) | D59 | Mọi cấu hình | TEST-SOC-001, TEST-SOC-009 |
| REQ-MEM-002 | BootROM ở `0x0000_0000`, SRAM ở `0x1000_0000`; kích thước là tham số (FPGA DE0-Nano: ROM 16 KB, SRAM 16 KB (D107); ASIC ROM 2 KB, SRAM 8 KB) | D26, D28, D77 | Theo CFG | TEST-SOC-001 |
| REQ-CLK-001 | Lõi (Ibex, bus, cluster, DMA, ngoại vi APB) **PHẢI** chạy một miền `clk_sys` 50 MHz; miền khác (MAC 125 MHz, VGA, SDRAM) chỉ có trên FPGA, cách ly bằng async FIFO hoặc bộ đồng bộ 2 FF | D27, D59 | Mọi cấu hình | Kiểm tra thiết kế, STA |
| REQ-RST-001 | Reset hệ thống **PHẢI** do SYSCTRL tạo (`rst_sys_no`, gộp reset nguồn, watchdog, reset mềm, `ndmreset`), nhả đồng bộ, nguyên nhân ghi vào `RESET_CAUSE` sống qua reset hệ thống | D52; BLK-SYSCTRL-001 | Mọi cấu hình | TEST-SOC-004 |
| REQ-IRQ-001 | Ngắt từ UART, GPIO, TIMER, cluster, DMA, MAC, VGA **PHẢI** là mức và được `intmap` gom thành `irq_fast_i[14:0]` của Ibex theo bảng mục 11.1; `intmap` **PHẢI** có thanh ghi trạng thái thô, mặt nạ và một bit ngắt phần mềm cho `irq_software_i`; SoC không có PLIC và CLINT; `irq_timer_i` lấy từ TIMER ở chế độ ghép 64 bit (D91), `irq_external_i` nối 0 | D14, D55, D86, D90, D91 | Mọi cấu hình | TEST-SOC-003 |
| REQ-PERF-001 | Đường A (MAC → cluster) **PHẢI** theo kịp tốc độ đường truyền Gigabit Ethernet: cluster `NumCores = 4` ≥ 125 MB/s ở 50 MHz (4 × 49 MB/s) | D27, D37 | FPGA | TEST-SOC-010, PPA-001 |
| REQ-PERF-002 | Hệ thống **NÊN** duy trì 720p30 RGB565 (55 MB/s) liên tục không mất gói; 1080p30 YUV420 (93 MB/s) băm ở độ phân giải gốc (VGA chỉ hiển thị bản thu nhỏ); mất gói được báo `LOST` | D10, D17, D37 | FPGA | TEST-SOC-010 |
| REQ-PERF-003 | Phải đo tăng tốc so với SHA-256 phần mềm trên Ibex (`mcycle` so `PERF_CYCLES`) và báo cáo cùng điều kiện (CLAUDE.md quy tắc 4) | D15, D20 | FPGA | TEST-SOC-010 |
| REQ-CFG-001 | Hai cấu hình `top_fpga` và `top_asic` **PHẢI** dùng chung RTL lõi; khác biệt chỉ ở: bộ nhớ và ROM (`prim_*`), `chip_<board>` (clock, PLL, pad), ngoại vi chỉ-FPGA bật bằng tham số, lớp TAP của debug, nguồn khởi động | D59 | Cả hai | Rà soát thiết kế; TEST-SOC-009 |
| REQ-CFG-002 | RTL lõi **PHẢI** theo quy tắc ASIC-friendly: một clock, không primitive riêng của Intel, không latch, không tri-state, CDC qua module đánh dấu | D59 | Mọi cấu hình | `make lint`; cổng Yosys (TBD-SOC-004) |
| REQ-DBG-001 | SoC **PHẢI** có cầu JTAG → AXI master (M3): 5 chân JTAG (`TCK`, `TMS`, `TDI`, `TDO`, `TRSTn`) trên ASIC, `sld_virtual_jtag` qua USB-Blaster trên FPGA; đọc/ghi một word lên bus; có cờ lỗi AXI | D79, D80 | Mọi cấu hình | TEST-SOC-008 |
| REQ-DBG-002 | SoC **PHẢI** nạp được chương trình vào SRAM qua JTAG: SYSCTRL giữ CPU ở reset, ghi SRAM qua cầu, thả reset | D80; BLK-BOOT-001 | Mọi cấu hình | TEST-SOC-008 |
| REQ-DBG-003 | Thanh ghi lệnh của cầu JTAG → AXI **PHẢI** có một bit yêu cầu reset hệ thống nối tới `ndmreset_i` của SYSCTRL, là **xung tự xóa** 1 chu kỳ `clk_sys` (D92), hoạt động cả khi bus treo; reset TAP (`TRSTn`, 5 chu kỳ `TMS` = 1) **KHÔNG ĐƯỢC** reset SoC | D88, D92 | Mọi cấu hình | TEST-SOC-008 |
| REQ-BOOT-001 | Khởi động **PHẢI** theo BLK-BOOT-001: ROM bootloader, nạp qua UART (khung header + CRC32), ứng dụng nhúng tùy chọn chọn bằng `SW[0]` | D77; REF-010 | Mọi cấu hình | TEST-BOOT-* của REF-010 |
| REQ-PPA-001 | Cluster `NumCores = 1` **PHẢI** ≤ 40% LE EP4CE22F17C6 (≤ 8 928 LE; D107); tổng SoC FPGA **PHẢI** nằm trong ngân sách LE do TBD-SOC-003 chốt khi biết kích thước các khối còn lại | D45 | FPGA | Quartus: PPA-001 |
| REQ-PPA-002 | `clk_sys` **PHẢI** đạt ≥ 50 MHz (Slow 85C, FPGA) | D27 | FPGA | Quartus STA: PPA-002 |
| REQ-SEC-001 | Cổng JTAG → AXI trên ASIC **PHẢI** khóa được (vô hiệu hóa sau bring-up); cơ chế khóa chưa chọn | **Hoãn (D97).** D80 | ASIC | TBD-SOC-005 |
| REQ-VER-001 | Mỗi IP **PHẢI** có đủ bộ file, test và mutation 100% trước khi nối vào SoC; SoC **PHẢI** có bench hệ thống chạy firmware trên cả hai cấu hình | CLAUDE.md quy tắc 3, 6; D59 | Mọi cấu hình | TEST-SOC-009 |
| REQ-VER-002 | Số liệu đưa vào báo cáo **PHẢI** nằm trong `results/` kèm commit, phiên bản tool và lệnh | CLAUDE.md quy tắc 7 | Mọi cấu hình | Rà soát |

# Tính năng và cấu hình

Cấu hình đích chọn bằng top: `top_fpga` hoặc `top_asic` (kèm tham số `SocTarget`, D59). **Mức (D14):** A bắt buộc cho luồng chính; B làm sau khi luồng chính chạy.

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-FPGA | FEAT-001…011: ROM 16 KB, SRAM 16 KB, `NumCores` = 1, DMA, SDRAM 32 MB của DE0-Nano (chưa có IP), UART (header GPIO_0), GPIO, TIMER, SYSCTRL, INTMAP, cầu JTAG qua `sld_virtual_jtag` | Không có | AXI 32 bit, APB 32 bit | Chạy trên DE0-Nano, demo | Mô phỏng hệ thống, Quartus, nạp board |
| CFG-ASIC | FEAT-001…003, 006, 008…010: ROM 2 KB, SRAM 8 KB (OpenRAM/DFFRAM, TBD), `NumCores` = 2, DMA 2 kênh, UART, GPIO, TIMER, SYSCTRL, INTMAP, SPI0 (B), cầu JTAG qua 5 chân thật | **Hoãn (D97).** MAC, SDRAM, VGA, SD host (chỉ FPGA) | AXI 32 bit, APB 32 bit | Đi tới GDSII | Mô phỏng, OpenLane2 (D44: sau lần chạy board) |

Ngoại vi board mức C (ENET1, camera D5M, TV decoder, Flash, EEPROM, LCD, SRAM 2 MB, audio) và mức D (USB OTG, PS/2, IrDA, HSMC, SMA) không có trong RTL v1; chân của chúng vẫn có trong `fpga/de0-nano/DE0_Nano_pins.qsf`. **Flash NOR không dùng (D77).**

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

Tên khối theo tên module. Cột trạng thái: **có** = IP đã gộp vào `main` (SPEC riêng); **chưa** = chưa có RTL.

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái |
|---|---|---|---|---|
| `ibex_wrapper` | Ibex RV32IMC (vendor, cấu hình `small`, D26; vendor bỏ `prim_fifo_sync` và `ibex_trvk`, D101) + hai cầu OBI→AXI tự viết (D84) cho cổng lệnh và cổng dữ liệu; nối ngắt `irq_*`, `boot_addr_i` | AXI master M0, M1; ngắt từ `intmap` | CLK-SYS / `rst_cpu_no` | có (BLK-IBEXW-001) |
| `axi_xbar` (`axi_interconnect`) | Crossbar AXI4 tự viết (D85) với bản đồ địa chỉ của SoC: 4 master × 5 slave, ID master 4 bit, DECERR; `top_fpga` khởi tạo trực tiếp, không có wrapper riêng | 4 master, các slave của mục 11.1 | CLK-SYS | có (BLK-AXIXBAR-001) |
| `apb_interconnect_wrapper` | Cầu AXI→APB (`axi_apb_bridge`) + bộ giải mã APB theo offset (mục 11.1); ngoại vi APB và `intmap` đặt ở `top_*` (D83, D86) | 1 AXI slave (S3); chín cổng APB master | CLK-SYS | có (module trong `rtl/top_fpga/`; `axi_apb_bridge`: BLK-AXIAPB-001) |
| `sha256_cluster` | Băm FILE/VIDEO theo đoạn, HMAC với keyring, hàng đợi kết quả đúng thứ tự (BLK-SHA256CL-001) | AXIS vào, APB, `irq_o` | CLK-SYS | có |
| `hash_path_wrapper` (tùy chọn) | Bộ chọn nguồn AXIS (MAC hoặc DMA) vào cluster và bộ chia luồng MAC → cluster + DMA `STREAM2MEM` (D37); gom cluster để `top_*` gọn và đổi cấu hình ASIC bằng tham số | AXIS từ MAC/DMA, tới cluster và DMA | CLK-SYS | chưa (TBD-SOC-007) |
| `dma` | Một kênh `MEM2STREAM`, không scatter-gather (D94); `MEM2MEM`, `STREAM2MEM`, scatter-gather để sau (TBD-SOC-018, mục 10.6) | AXI master M2 (chỉ đọc), thanh ghi ở S4 (qua `axi_apb_bridge`, D95), AXIS | CLK-SYS | có (BLK-DMA-001) |
| `sdram_ctrl` | Điều khiển SDRAM 128 MB; cổng riêng cho VGA scan-out, ưu tiên VGA | AXI slave S2, chân SDRAM | `clk_sdram` + async FIFO | chưa (FPGA) |
| `eth_mac_udp` | RGMII MAC, parser Ethernet/IPv4/UDP, ARP, header ứng dụng → AXIS + `tuser`, đường gửi (mục 10.7) | AXIS ra, AXI-Lite slave S5, chân RGMII | `clk_eth_*` + async FIFO | chưa (FPGA) |
| `vga_ctrl`, `sd_host`, `spi_host` | VGA 1280×720@60 (đọc frame buffer SDRAM), SD (SPI mode), SPI0 (flash ASIC) | APB, chân | CLK-SYS / `clk_vga` | chưa (mức B) |
| `rom`, `sram` | BootROM (khởi tạo từ `.hex`) và SRAM: hai instance của IP `axi_mem` (M9K trên FPGA; ROM `ReadOnly = 1`); macro SRAM của ASIC hoãn (D97) | AXI slave S0, S1 | CLK-SYS | có (`axi_mem`, BLK-AXIMEM-001) |
| `uart`, `gpio`, `timer`, `sysctrl` | Ngoại vi APB (BLK-UART-001, BLK-GPIO-001, BLK-TIMER-001, BLK-SYSCTRL-001); TIMER có chế độ 64 bit (D91), SYSCTRL có `rst_cpu_no` (D87) | APB, chân, `irq_o`, `wdt_rst_o`, `irq_timer_o`, `rst_sys_no`, `rst_cpu_no` | CLK-SYS; `sysctrl` ở `rst_por_ni` | có |
| `intmap` | Gom ngắt mức (tối đa 15 nguồn) thành `irq_fast_i[14:0]` của Ibex: trạng thái thô, mặt nạ, ngắt phần mềm `irq_software_i` (D86); IP tự viết, thanh ghi qua reggen | APB slave, ngắt mức vào, `irq_fast_o[14:0]`, `irq_software_o` | CLK-SYS | có (BLK-INTMAP-001) |
| `jtag_axi_bridge` (`sysdbg`) | Cầu JTAG → AXI master M3: TAP, DTM (`sysdbg_dtm`), khối `dmi → AXI` (D80) | 5 chân JTAG (ASIC) hoặc `sld_virtual_jtag` (FPGA), AXI master | `clk_tck` + CDC sang CLK-SYS | có trên FPGA (`sysdbg_dtm`, `sysdbg_vjtag_altera`, `dmi_axi`, BLK-DMIAXI-001); TAP 5 chân cho ASIC chưa có |
| `chip_de0nano`, `chip_sky130` | Pad, PLL (FPGA), đồng bộ nút reset, ánh xạ chân board | Chân board | Mọi miền | `chip_de0nano` có (BLK-CHIPDE0NANO-001); `chip_sky130` chưa (hoãn, D97) |
| `top_fpga`, `top_asic` | Ghép các khối trên, đặt tham số cấu hình | – | – | `top_fpga` có (BLK-TOPFPGA-001); `top_asic` chưa (hoãn, D97) |

## Block diagram

Hình dưới là sơ đồ khối mức SoC: bốn master (Ibex qua hai cổng M0 và M1, DMA ở M2, cầu JTAG → AXI ở M3) đi vào crossbar AXI4; crossbar nối bộ nhớ, bộ điều khiển SDRAM, thanh ghi DMA và MAC, và cầu AXI → APB; mạng APB nối các ngoại vi. Khối nằm ngoài khung SoC là thế giới bên ngoài: chân JTAG, chip SDRAM, chân UART và chân GPIO.

![SoC — master, crossbar AXI4, bộ nhớ và mạng APB (nguồn docs/system/soc_arch.dgm.yml)](soc_arch.svg){width=100%}

Ba đường dữ liệu vào cụm SHA-256 (A: MAC, B: DMA, C: CPU qua APB) được vẽ riêng vì chúng đi ngoài mạng bus:

![Ba đường dữ liệu vào cụm SHA-256 (nguồn docs/system/soc_hash.dgm.yml)](soc_hash.svg){width=100%}

## Giao dịch và luồng dữ liệu

- **Đường A (thời gian thực):** PC → UDP → `eth_mac_udp` (kiểm CRC, IPv4, UDP, header ứng dụng) → AXIS với `tuser` → cluster băm ngay khi nhận; đồng thời DMA `STREAM2MEM` ghi một bản payload vào SDRAM cho VGA (nếu `FB_EN`).
- **Đường B:** SDRAM → DMA `MEM2STREAM` → cluster (băm lại khi mất gói, băm file từ thẻ SD, chạy cluster trước khi có MAC).
- **Đường C:** CPU ghi `CPU_DATA` qua APB (Merkle tầng 2, hash chain, HMAC của tag).
- **Kết quả:** cluster đẩy kết quả vào FIFO theo đúng thứ tự chấp nhận; CPU đọc qua APB (đọc `RES_META` là pop), ghép Merkle tầng 2 và hash chain, ghi gói `RESULT` vào TX buffer của MAC.
- **Truy cập bus qua JTAG:** debugger → TAP → DTM → khối `dmi → AXI` → master M3 → crossbar → bất kỳ slave nào (kể cả cầu APB). Không đi qua CPU.
- **Khởi động:** reset → Ibex lấy lệnh tại `0x0000_0080` (M0 → S0 ROM) → bootloader (BLK-BOOT-001).

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Địa chỉ không thuộc slave nào luôn trả `DECERR`, không treo bus | TEST-SOC-001 |
| INV-002 | Mọi kết quả băm ra đúng thứ tự chấp nhận message, kể cả khi lane nào xong trước (bảo đảm bởi cluster) | TEST-SOC-007 |
| INV-003 | Không có đường đọc ngược khóa HMAC hay trạng thái ipad/opad qua bus, APB hay JTAG | TEST-SOC-011 |
| INV-004 | Reset hệ thống chỉ do SYSCTRL tạo; không khối nào tự reset khối khác | TEST-SOC-004 |
| INV-005 | Cổng dữ liệu AXIS của cluster không đi qua crossbar | Rà soát thiết kế |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên SoC | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-CLK | Clock 50 MHz + reset nguồn | – | Vào | – | Bắt buộc | Mọi |
| IF-UART | UART 8N1, 115200 mặc định | Thiết bị | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-GPIO | 32 vào, 32 ra | Thiết bị | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-JTAG | JTAG IEEE 1149.1 (5 chân) hoặc `sld_virtual_jtag` | Thiết bị debug | Vào/ra | `clk_tck` | Bắt buộc | ASIC: chân thật; FPGA: USB-Blaster |
| IF-ETH | RGMII 125 MHz DDR (MII 100 Mbps dự phòng), MDIO | MAC | Vào/ra | `clk_eth_*` | Bắt buộc cho luồng video | FPGA |
| IF-SDRAM | SDRAM 128 MB, 32 bit | Controller | Vào/ra | `clk_sdram` | Bắt buộc | FPGA |
| IF-VGA | VGA 1280×720@60 | Nguồn | Ra | `clk_vga` | Mức B | FPGA |
| IF-SD | Thẻ SD, SPI mode | Host | Vào/ra | CLK-SYS | Mức B | FPGA |
| IF-SPI | SPI master mode 0/3 (flash cho ASIC) | Master | Vào/ra | CLK-SYS | Mức B | ASIC (FPGA tùy chọn) |

## Danh sách cổng đầy đủ

Chân FPGA lấy từ `fpga/de0-nano/DE0_Nano_pins.qsf` (các chân trích từ manual v1.9); danh sách đầy đủ sẽ nằm trong manifest `top_fpga.yml` khi có (TBD-SOC-002). Cổng cấp cao:

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Cấu hình |
|---|---|---|---|---|---|---|---|
| `clk_i` (`CLOCK_50`) | vào | 1 | Clock board 50 MHz | – | Clock | – | Mọi |
| `rst_por_ni` (`KEY[0]` và PLL locked) | vào | 1 | Reset nguồn | async | Reset | – | Mọi |
| `boot_sel_i` (`SW[0]`) | vào | 1 | Chọn nạp qua UART (BLK-BOOT-001) | CLK-SYS (qua 2 FF) | Dữ liệu | – | Mọi |
| `uart_rx_i`, `uart_tx_o` | vào, ra | 1, 1 | Console 115200 8N1 | CLK-SYS | Dữ liệu | tx = 1 | Mọi |
| `gpio_in_i`, `gpio_out_o` | vào, ra | 32, 32 | SW/KEY vào; LED ra | CLK-SYS | Dữ liệu | out = 0 | Mọi |
| `jtag_tck_i`, `jtag_tms_i`, `jtag_tdi_i`, `jtag_trst_ni`, `jtag_tdo_o` | vào, ra | 1 mỗi cái | 5 chân JTAG | `clk_tck` | Dữ liệu | – | ASIC (FPGA dùng `sld_virtual_jtag`, không có chân) |
| SDRAM (`DRAM_*`) | vào/ra | theo board | Bus SDRAM | `clk_sdram` | Dữ liệu | – | FPGA |
| RGMII + MDIO (`ENET0_*`) | vào/ra | theo board | Ethernet | `clk_eth_*` | Dữ liệu | – | FPGA |
| VGA (`VGA_*`), SD (`SD_*`) | ra, vào/ra | theo board | Hiển thị, thẻ nhớ | `clk_vga`, CLK-SYS | Dữ liệu | – | FPGA |
| `spi_*` | vào/ra | 4 | SPI0 | CLK-SYS | Dữ liệu | CS = 1 | ASIC |

## Hành vi giao thức

- **AXI4:** theo REF-001; burst INCR tối đa 16 beat; không hỗ trợ xen kẽ (interleave) giữa các ID ở v1; phân xử round-robin trên mỗi slave. Kiểm bằng SBY formal (VALID giữ ổn định tới READY, không mất beat, đếm burst đúng).
- **OBI → AXI (Ibex):** mỗi yêu cầu `req/gnt/rvalid` thành một giao dịch single-beat; số yêu cầu chờ tối đa là TBD-SOC-009; lỗi `SLVERR`/`DECERR` trả về Ibex qua `err`.
- **APB4:** `PSTRB` và `PSLVERR`; địa chỉ ngoài cửa sổ của một ngoại vi có thể lặp lại trong 4 KB (UART, D62): firmware **PHẢI KHÔNG** dựa vào lỗi để phát hiện địa chỉ sai.
- **AXI4-Stream:** `tdata[31:0]` (byte đầu ở `[31:24]`), `tkeep[3:0]` dồn trái, `tlast` kết thúc message, `tuser` lấy ở beat đầu; beat đầu của message là beat sau beat `tlast` trước đó. Chi tiết ở BLK-SHA256CL-001.

## Ngắt và sự kiện

SoC không có PLIC và CLINT (D86). Ngắt mức của các ngoại vi đi vào IP `intmap`, `intmap` gom thành `irq_fast_i[14:0]` của Ibex và cấp `irq_software_i` từ một bit thanh ghi. Ibex tự phân loại ngắt qua `mie`/`mip` (bit 16…30 cho `irq_fast_i`), nên `intmap` không cần ưu tiên: ưu tiên là thứ tự bit của Ibex. `irq_timer_i` do TIMER cấp (chế độ 64 bit ghép `TIMER0` + `TIMER1`, D91: `COUNT64 ≥ CMP64`); `irq_external_i` nối 0, mọi ngoại vi vào `irq_fast_i` (D90).

![Nguồn ngắt, intmap tới Ibex (nguồn docs/system/soc_irq.dgm.yml)](soc_irq.svg){width=82%}

Tất cả là ngắt mức (D55). Chỉ số nguồn theo mục 11.1.

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` của UART, GPIO, TIMER, cluster | Mức cao | Theo từng IP (thanh ghi trạng thái và mặt nạ) | Firmware xóa trạng thái trong IP | Mặt nạ trong IP, mặt nạ thứ hai trong `intmap`, `mie` của Ibex | Không (CLK-SYS) | 0 |
| DMA (nguồn 6) | Mức cao | Theo IP (BLK-DMA-001); đã nối trong `top_fpga` | Firmware xóa trạng thái trong IP | `intmap`, `mie` | Không (CLK-SYS) | 0 |
| MAC RX, MAC error, VGA vsync, SPI, SD | Mức cao | Theo IP (chưa có) | Theo IP | `intmap`, `mie` | MAC/VGA qua bộ đồng bộ | 0 |
| `irq_software_o` của `intmap` | Mức cao | Ghi bit phần mềm trong `intmap` | Ghi xóa bit | `mie.MSIE` | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Reset watchdog | `wdt_rst_o` của TIMER là mức giữ tới `rst_ni`; bên tích hợp **PHẢI** để SYSCTRL reset cả TIMER trong reset do watchdog gây ra, nếu không SoC kẹt trong reset | Đã chốt (ASM-003 của BLK-SYSCTRL-001) |
| `ndmreset` | Không có Debug Module (D80); đầu vào `ndmreset_i` của SYSCTRL **PHẢI** nối bit yêu cầu reset trong thanh ghi lệnh của cầu JTAG → AXI (REQ-DBG-003); bit này tác dụng cả khi bus treo; nguyên nhân ghi vào `RESET_CAUSE.dm` | Đã chốt (D88); chưa cài (cầu JTAG chưa có; `top_fpga` nối `ndmreset_i = 0`) |
| `wdt_pause_i` | Ibex không có debug mode (D80), nên `wdt_pause_i` nối 0 trừ khi có nguồn khác; **PHẢI** đồng bộ với `clk_i` nếu có | Đã chốt (ASM-001 của BLK-TIMER-001) |
| `rst_por_ni` | `chip_<board>` **PHẢI** bảo đảm `rst_por_ni` nhả đồng bộ với `clk_i` | Đã chốt (D70) |
| CPU giữ ở reset | SYSCTRL **PHẢI** có thanh ghi giữ CPU ở reset cho đường nạp JTAG (REQ-DBG-002) | Đã chốt (D87) và đã cài: SYSCTRL có thanh ghi giữ CPU (`CPU_CTRL.hold`) và cổng `rst_cpu_no`, nối vào `rst_ni` của Ibex trong `top_fpga` (TBD-SOC-011); đường nạp qua JTAG chưa có vì cầu JTAG → AXI chưa có |
| `boot_sel_i` | Nối chân `SW[0]`, đồng bộ qua 2 FF trong SYSCTRL | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27), mục tiêu ASIC 50 MHz tt | PLL0 từ `CLOCK_50` (FPGA); chân clock (ASIC) | Gốc | Không gating |
| `clk_sdram` | `clk_sdram` | Lên | 100 MHz (+ bản dịch pha cho chân SDRAM_CLK) | PLL0 | Không đồng bộ chặt với CLK-SYS | Không (FPGA) |
| `clk_vga` | `clk_vga` | Lên | 74,25 MHz | PLL1 | Bất đồng bộ | Không (FPGA) |
| `clk_eth_rx` | `enet_rx_clk` | Lên (DDR) | 125 MHz, lấy từ PHY | PHY | Bất đồng bộ | Không (FPGA) |
| `clk_eth_tx` | `enet_gtx_clk` | Lên (DDR) | 125 MHz (+ dịch 90°) | PLL2 | Bất đồng bộ | Không (FPGA) |
| `clk_tck` | TCK hoặc clock của `sld_virtual_jtag` | Lên | ≪ CLK-SYS | JTAG | Bất đồng bộ | Không |

Kiểm tra băng thông ở `clk_sys` = 50 MHz: AXIS 32 bit = 200 MB/s ≥ 125 MB/s của GbE; mỗi engine SHA đạt khoảng 49 MB/s (64 B / 65 cycle) nên 4 engine khoảng 197 MB/s.

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | `clk_eth_rx` → CLK-SYS | Dữ liệu MAC RX | Async FIFO (con trỏ gray) | TEST-SOC-007, SBY formal |
| CDC-002 | CLK-SYS → `clk_eth_tx` | Dữ liệu MAC TX | Async FIFO | TEST-SOC-007 |
| CDC-003 | `clk_sdram` ↔ CLK-SYS | Yêu cầu và dữ liệu SDRAM | Async FIFO | Test của SDRAM controller |
| CDC-004 | `clk_vga` ← SDRAM | Pixel scan-out | Async FIFO | Test của VGA |
| CDC-005 | `clk_tck` ↔ CLK-SYS | Yêu cầu và phản hồi DMI của cầu JTAG | Bắt tay hai pha/toggle + 2 FF (`sysdbg_dtm`) | TEST-SOC-008; mutation của `sysdbg_dtm` |
| CDC-006 | chân → CLK-SYS | `boot_sel_i`, `pll_locked_i`, `uart_rx_i`, `gpio_in_i` | Bộ đồng bộ 2 FF trong từng IP | Test của từng IP |

Lõi chỉ một miền (REQ-CLK-001); mọi CDC nằm ở biên và dùng module riêng đã đánh dấu.

## Miền reset và trình tự

![Nguồn reset, SYSCTRL và các miền reset (nguồn docs/system/soc_signals.dgm.yml)](soc_signals.svg){width=91%}


| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-POR | `rst_por_ni` | Tích cực mức thấp | Bất đồng bộ | SYSCTRL (thanh ghi và bộ reset), cầu JTAG | Do `chip_<board>` bảo đảm đồng bộ (D70) | `RESET_CAUSE.por` đặt |
| RST-SYS | `rst_sys_no` | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả | Toàn SoC trừ SYSCTRL và cầu JTAG | Đồng bộ với CLK-SYS, giữ ≥ `ResetCycles` (BLK-SYSCTRL-001) | Mọi thanh ghi về giá trị reset của IP |

Nguồn reset: `rst_por_ni` (nút `KEY[0]` và PLL locked), watchdog bite (`wdt_rst_o`), reset mềm (`SOFT_RESET`, khóa 0xA5), yêu cầu reset từ cầu JTAG (bit trong thanh ghi lệnh, D88). SYSCTRL chốt nguyên nhân vào `RESET_CAUSE` (`por`, `wdt`, `sw`, `dm`) rồi tạo `rst_sys_no`. Trình tự khởi động sau reset: xem BLK-BOOT-001.

## Power intent

Không áp dụng: một miền nguồn, chưa có power gating hay clock gating trong lõi.

# Tham số và cấu hình elaboration

Nguồn duy nhất: `parameters` trong manifest `top_*` (`rtl/top_fpga/top_fpga.yml` đã có: `RomWords`, `RomInit`, `SramWords`, `NumCores`, `InFifoDepth`, `SocTarget`; `chip_de0nano.yml`: `ClkMult`, `ClkDiv`, `RomWords`, `RomInit`; `top_asic` chưa có). Tên theo D22.

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng |
|---|---|---|---|---|---|---|
| `SocTarget` | Chọn đích (D59) | 0 | 0 = FPGA, 1 = ASIC | – | – | Bật/tắt khối chỉ-FPGA, đặt giá trị `SYSCTRL.TARGET` |
| `NumCores` | Số engine SHA | 4 (FPGA), 2 (ASIC) | 1, 2, 4, 8 | lane | – | Diện tích, thông lượng cluster |
| `RomBytes` | Kích thước BootROM | theo BLK-BOOT-001 | 2 KB…64 KB | byte | `SocTarget` | Cỡ M9K, ngân sách LE |
| `SramBytes` | Kích thước SRAM | 16 KB (FPGA DE0-Nano, D107), 8 KB (ASIC) | 8 KB…64 KB | byte | `SocTarget` | Bản đồ địa chỉ, ngân sách M9K |
| `DmaChannels` | Số kênh DMA | 1 ở lần chạy đầu (D94); sau: 4 (FPGA), 2 (ASIC) | 1…4 | kênh | – | Diện tích |
| `DmaMaxBurst` | Số beat tối đa mỗi burst đọc của DMA | 16 (1 nếu `XbarBurstEn = 0`) | 1…16 | beat | `XbarBurstEn` | Thông lượng, độ trễ Ibex |
| `XbarNumMasters` | Số master của crossbar | 4 | 1…8 | master | – | Master vắng mặt thì tie-off, không tốn LE (D90) |
| `XbarNumSlaves` | Số slave của crossbar | 6 | 1…16 | slave | `SocTarget` | Slave vắng mặt trả `DECERR` (REQ-MEM-001) |
| `XbarIdWidth` | Độ rộng ID AXI | 4 | 1…8 | bit | – | Quyết định số giao dịch đang bay tối đa |
| `XbarBurstEn` | Hỗ trợ burst (INCR, `len > 0`) | 1 | 0, 1 | – | – | 0 = chỉ giao dịch đơn, tiết kiệm LE |
| `XbarMaxOutstanding` | Số giao dịch outstanding tối đa trên mỗi master | 4 | 1…16 | giao dịch | – | Diện tích và độ trễ |
| `HasMac`, `HasSdram`, `HasVga`, `HasSd` | Bật ngoại vi chỉ-FPGA | 1 (FPGA), 0 (ASIC) | 0, 1 | – | `SocTarget` | Không ánh xạ slave nếu 0 (DECERR) |
| `HasSpi` | Bật SPI0 | 0 (FPGA), 1 (ASIC) | 0, 1 | – | – | Nguồn khởi động ASIC |
| `JtagPhy` | Lớp TAP của cầu JTAG | 0 (FPGA) | 0 = `sld_virtual_jtag`, 1 = TAP thật 5 chân | – | `SocTarget` | Chọn file TAP trong danh sách file |
| `UartBaudNco` | Hằng NCO của UART khi reset | 2416 (115200 @ 50 MHz) | 16 bit | – | – | Baud mặc định của bootloader |

Kiểm tra giá trị hợp lệ lúc elaborate (`$error`): `top_fpga` đã có cho `RomWords`, `SramWords` (phải là lũy thừa 2); chưa có test cấu hình sai (BLK-TOPFPGA-001, TBD-006).

# Biểu diễn dữ liệu và số học

## `tuser` của AXI4-Stream vào cluster (D28, D39)

| Bit | Tên | Ý nghĩa |
|---|---|---|
| [52:21] | `frame_id` | Số thứ tự frame (32 bit); cluster đưa nguyên vào kết quả |
| [20:5] | `stream_id` | ID của luồng |
| [4:3] | `mode` | 0 = FILE, 1 = VIDEO 720p (chia đoạn 4 KB), 2 = VIDEO 1080p (như 1), 3 = dự trữ (báo lỗi `mode`) |
| [2] | `hmac` | Message dùng HMAC (chỉ với `mode = FILE`) |
| [1:0] | `keyslot` | Chọn key HMAC (0 đến 3) |

`chunk_idx` do cluster tự sinh khi chia đoạn nên không nằm trong `tuser`.

## Header gói UDP PC ↔ board (cổng 5000, 24 byte, big-endian)

| Byte | Trường | Mô tả |
|---|---|---|
| 0–1 | `magic` | `0x5356` ("SV") |
| 2 | `version` | `1` |
| 3 | `type` | 0 = DATA, 1 = CMD, 0x80 = RESULT, 0x81 = ACK/NACK |
| 4 | `mode` | 0 = FILE (gồm cả text), 1 = 720P_RGB565 (gồm cả webcam), 2 = 1080P_YUV420 |
| 5 | `flags` | [0] SOF, [1] EOF, [2] HMAC, [3] END_STREAM, [5:4] keyslot |
| 6–7 | `stream_id` | ID luồng |
| 8–11 | `frame_id` | Số thứ tự frame (FILE luôn là 0) |
| 12–15 | `offset` | Offset byte của payload trong message |
| 16–19 | `msg_len` | Tổng độ dài message, có nghĩa khi SOF = 1 |
| 20–21 | `payload_len` | Độ dài payload của gói này |
| 22–23 | `seq` | Số thứ tự gói (modulo 65536) để phát hiện mất gói |

Payload tối đa **1408 byte** (22 block 64 byte). Gói IP = 20 B IP + 8 B UDP + 24 B header + 1408 B payload = 1460 B ≤ MTU 1500, nên không phân mảnh. Băm on-the-fly cần các gói đến đúng thứ tự: nếu `offset` không liên tục hoặc `seq` nhảy thì frame bị đánh dấu `LOST`, board gửi NACK và PC gửi lại cả frame. Board không kiểm UDP checksum, PC gửi checksum = 0 (REF-005, D28).

## Gói kết quả (board → PC, `type` = 0x80)

Header, rồi: `status` (1 B: 0 = OK, 1 = VERIFIED, 2 = TAMPERED, 3 = LOST, 4 = ERROR) · `digest` (32 B) · `chain` (32 B, giá trị `C_i`) · `tag` (32 B, chỉ ở gói END_STREAM).

## Quy ước số

Thanh ghi 32 bit, little-endian (RISC-V); dữ liệu mạng và digest big-endian (byte đầu ở bit cao). Không có số học tại mức SoC.

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Trạng thái hệ thống chỉ ở mức vòng đời: **Reset** → **Boot** (BLK-BOOT-001) → **Chạy firmware** (xử lý ngắt kết quả, nhận gói, gửi `RESULT`) → có thể quay lại **Reset** do watchdog, reset mềm hoặc yêu cầu JTAG. Máy trạng thái chi tiết của từng khối nằm ở SPEC của khối đó.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Firmware nạp `KEY_*` và `KEY_CMD.load` | Cluster tự tính ipad/opad bằng engine ở chế độ RAW; khóa không ra khỏi phần cứng | `KEY_STATUS.valid` | Theo BLK-SHA256CL-001 |
| OP-002 | Gói UDP `DATA` (đường A) | MAC parse, AXIS vào cluster; cluster băm theo đoạn; kết quả vào FIFO | `irq` cluster, kết quả đúng thứ tự | Thông lượng mục 13 |
| OP-003 | Descriptor DMA `MEM2STREAM` (đường B) | DMA đọc SDRAM, đẩy AXIS vào cluster (chế độ FILE hoặc video) | `CH_STATUS.DONE`, `irq` DMA | Theo DMA |
| OP-004 | Firmware ghi `CPU_DATA` (đường C) | Cluster nhận message qua APB (tầng 2 Merkle, hash chain, HMAC của tag) | Kết quả trong FIFO | Chậm, dùng cho message nhỏ |
| OP-005 | Debugger quét DR qua JTAG | Cầu thực hiện một giao dịch AXI đọc hoặc ghi một word | Trạng thái xong hoặc lỗi trong thanh ghi cầu | Nhiều chu kỳ TCK |
| OP-006 | PC gửi `CMD` (manifest) hoặc firmware đọc manifest từ SD | VERIFY: so `D_i`, `C_i`, `tag` với manifest | `status` VERIFIED hoặc TAMPERED hoặc LOST | Theo kịch bản |
| OP-007 | Reset (nguồn, watchdog, mềm) | SYSCTRL ghi `RESET_CAUSE`, tạo `rst_sys_no`; Ibex chạy lại từ ROM | Boot | `ResetCycles` + 2 chu kỳ |

### Kịch bản ứng dụng (PC ↔ board)

1. **SIGN:** PC gửi video gốc. Board, đóng vai thiết bị tin cậy giữ khóa trong keyring, tính `D_i`, `C_i` và `tag`; PC lưu thành **manifest** JSON.
2. **VERIFY:** PC gửi video cần kiểm cùng manifest (gói `CMD`, hoặc board đọc từ SD). Board tính lại `D_i` và so với manifest: khớp là VERIFIED, lệch là TAMPERED. Chèn hoặc xóa frame làm chuỗi `C_i` lệch từ frame đó trở đi; `tag` cuối cùng chứng minh toàn luồng.
3. **FILE:** băm hoặc HMAC file bất kỳ; kết quả phải khớp `sha256sum` và `hashlib`.

**Hash chain** (v1 bằng firmware, v2 bằng phần cứng là TBD): `C_0 = 0^256`, `C_i = SHA256(C_{i-1} ‖ frame_id_i ‖ D_i)`; `tag = HMAC(K, C_n ‖ n)`.

### Ứng dụng PC `sw/pc_app/sha_soc.py` (D16, D17; chưa có mã)

Script Python chạy trong terminal, OpenCV đọc video và webcam. Menu hai bước: chọn dữ liệu (video 720p file, video 1080p file, webcam 720p, file bất kỳ, text) rồi chọn kịch bản (hash thuần, SIGN, VERIFY). Webcam `/dev/video0` cho 1280×720 MJPEG ở 30 fps (đã đo); PC giải nén, đổi sang RGB565 và gửi `mode = 1` (≈ 55 MB/s); webcam không có 1080p nên 1080p chỉ dùng file. Mỗi kết quả được đối chiếu với `hashlib`/`hmac` trên PC; script in thông lượng và trạng thái. Chế độ text qua UART (115200 8N1) cho demo khi không có mạng. Rủi ro: Python gửi khoảng 40 000 gói UDP mỗi giây; nghẽn thì gửi theo lô (`sendmmsg`) hoặc viết helper C; cần đo sớm (TBD-SOC-012).

## Hành vi theo cycle

Không áp dụng ở mức SoC: waveform thuộc SPEC của từng IP (chưa có waveform WaveDrom nào; TBD của từng IP).

## Phân xử, đệm và thông lượng

- Crossbar phân xử round-robin trên mỗi slave; SDRAM controller ưu tiên VGA scan-out.
- Băng thông SDRAM (100 MHz × 32 bit, đỉnh 400 MB/s, hiệu dụng ≈ 260 MB/s): ghi frame ≤ ≈ 93 MB/s (1080p30) + đọc VGA 720p60 RGB565 ≈ 110 MB/s ≈ 203 MB/s (D37: đường A không đọc lại SDRAM để băm).
- Cluster: `NumCores = 4` đạt 3,806× so với `NumCores = 1` trên chuỗi 64 đoạn (BLK-SHA256CL-001, kết quả đo).
- Nguồn 1 word/cycle cho cluster; FIFO vào mỗi lane 4 KB cho phép 4 engine chạy song song thật.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-ROM | ROM | `RomBytes` | AXI slave S0 | TBD-SOC-009 | Không | Khởi tạo từ `.hex` (BLK-BOOT-001) | Không | FPGA: M9K; ASIC: ROM tổng hợp |
| MEM-SRAM | SRAM | `SramBytes` | AXI slave S1 | TBD-SOC-009 | Byte (`PSTRB`/`wstrb`) | Không (xóa bằng phần mềm) | Không | FPGA: M9K; ASIC: OpenRAM hoặc flop (D28, TBD) |
| MEM-SDRAM | SDRAM | 128 MB | AXI slave S2 | nhiều chu kỳ | Byte | Controller khởi tạo | Không | Chip SDRAM trên board, chỉ FPGA |
| MEM-FIFO | FIFO trong cluster, DMA, MAC | theo IP | – | – | – | – | – | `prim_fifo_sync` (M9K trên FPGA) |

**Flash khác SRAM:** flash không mất dữ liệu khi tắt nguồn, SRAM thì mất; vì vậy flash không thay bằng macro SRAM khi làm ASIC. Bảng phân loại đầy đủ ở BLK-BOOT-001 (flash NOR của DE0-Nano không dùng, D77).

## DMA (tóm tắt; đã có IP, BLK-DMA-001)

**Phạm vi lần chạy board đầu (D89, D94):** một kênh, chỉ `MEM2STREAM`, không scatter-gather, không descriptor. Firmware ghi `SRC_ADDR` (căn 4 byte), `LEN` (byte), `TUSER_LO/HI` (53 bit, mục 9.1) rồi `CTRL.START`; DMA đọc bộ nhớ bằng burst INCR tối đa `DmaMaxBurst` beat (1…16, không vượt biên 4 KB, một burst outstanding) qua master M2 và đẩy AXIS vào cluster.

- **Thứ tự byte:** bộ nhớ little-endian, cluster nhận byte đầu ở `tdata[31:24]`, nên DMA **đảo byte mỗi word**; `tkeep` dồn trái ở beat cuối; `tlast` ở byte cuối của `LEN`; `tuser` giữ suốt message.
- **Lỗi đọc:** `RRESP` lỗi thì DMA vẫn đẩy đủ số beat để giữ khung message, đặt `STATUS.ERR`; firmware bỏ kết quả tương ứng.
- **Thanh ghi:** `rtl/dma/dma_regs.yml` (reggen), truy cập qua slave AXI S4 `0x5001_0000` → `axi_apb_bridge` → `dma_reg_top` (D95). Chi tiết ở SPEC IP `dma` (BLK-DMA-001).
- Nguồn ở lần chạy đầu là SRAM trên chip (chưa có SDRAM).

**Để sau (TBD-SOC-018):** nhiều kênh (`DmaChannels`), scatter-gather với descriptor 16 byte dưới đây, `MEM2MEM`, `STREAM2MEM`.

| Word | Trường (descriptor, để sau) |
|---|---|
| 0 | `SRC_ADDR` |
| 1 | `DST_ADDR` |
| 2 | [23:0] `LEN` (byte), [24] `IRQ_ON_DONE`, [25] `LAST_DESC`, [26] `TLAST_AT_END`, [31:27] dự trữ |
| 3 | `NEXT_DESC` (0 = hết chuỗi) |

## GbE MAC + UDP offload (tóm tắt; chưa có IP, chỉ FPGA)

- **RX:** RGMII 125 MHz DDR → `IDDR` → MAC RX (bỏ preamble/SFD, kiểm CRC32) → async FIFO → parser: EtherType IPv4 hoặc ARP; IPv4 chỉ IHL = 5, kiểm checksum header, không nhận phân mảnh; UDP cổng đích `UDP_PORT` (mặc định 5000), bỏ qua UDP checksum (REF-005); header ứng dụng → AXIS payload + `tuser`, đồng thời ghi SDRAM qua DMA nếu `FB_EN`. ARP responder bằng phần cứng. Không hỗ trợ ICMP, TCP, IP option, phân mảnh. Chế độ dự phòng MII 100 Mbps (jumper JP1).
- **TX:** CPU ghi gói kết quả (≤ 256 byte payload UDP) vào TX buffer; MAC tự thêm header Ethernet/IP/UDP, IP checksum, CRC32 rồi gửi qua RGMII (`GTX_CLK` dịch 90°).

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Mỗi IP có `rtl/<ip>/<ip>_regs.yml` (D25), sinh `<ip>_reg_pkg.sv`, `<ip>_reg_top.sv`, `<ip>_regs.h`. Tài liệu này **không** lặp lại thanh ghi của IP đã có; xem SPEC của IP. Thanh ghi DMA nằm ở `rtl/dma/dma_regs.yml` (BLK-DMA-001); thanh ghi MAC hiện chỉ có ở mục 11.5 vì chưa có IP (TBD-SOC-006).

### Bản đồ địa chỉ (nguồn tạm thời, TBD-SOC-002)

| Địa chỉ bắt đầu | Kích thước | Slave | Nội dung | FPGA | ASIC |
|---|---|---|---|---|---|
| `0x0000_0000` | `RomBytes` (FPGA tham số, ASIC 2 KB) | S0 | BootROM | ✅ | ✅ |
| `0x1000_0000` | `SramBytes` (64 KB FPGA, 8 KB ASIC) | S1 | SRAM on-chip | ✅ | ✅ |
| `0x4000_0000` | 1 MB | S3 | Vùng APB (bảng dưới) | ✅ | ✅ |
| `0x5001_0000` | 64 KB | S4 | Thanh ghi DMA | ✅ | ✅ |
| `0x5002_0000` | 64 KB | S5 | Thanh ghi GbE MAC/UDP | ✅ | ❌ |
| `0x8000_0000` | 128 MB | S2 | SDRAM | ✅ | ❌ |

Master M3 (cầu JTAG → AXI) nhìn thấy toàn bản đồ. S6, S7 dự trữ; vùng debug `0x1A11_0000` của Debug Module không còn (D80).

**Vùng APB (`0x4000_0000`):**

| Offset | Ngoại vi | Nguồn `irq_fast_i` | SPEC |
|---|---|---|---|
| `0x0_0000` | UART0 (console 115200 8N1) | 0 | BLK-UART-001 |
| `0x0_1000` | GPIO | 1 | BLK-GPIO-001 |
| `0x0_2000` | TIMER (2 timer + watchdog) | 2 | BLK-TIMER-001 |
| `0x0_3000` | SPI0 | 3 | chưa có |
| `0x0_4000` | SD host | 4 | chưa có |
| `0x0_5000` | VGA | 8 (vsync) | chưa có |
| `0x0_6000` | SYSCTRL | không | BLK-SYSCTRL-001 |
| `0x0_7000` | `sha256_cluster` (cửa sổ 512 byte) | 5 | BLK-SHA256CL-001 |
| `0x0_8000` | INTMAP (trạng thái thô, mặt nạ, ngắt phần mềm) | `irq_software_i` (đầu ra) | BLK-INTMAP-001 |

### Nguồn ngắt `intmap`

Chỉ số = bit của `irq_fast_i`: 0 UART · 1 GPIO · 2 TIMER · 3 SPI · 4 SD · 5 SHA · 6 DMA · 7 MAC RX · 8 VGA vsync · 9 MAC error · 10…14 dự trữ. Đây là bảng viết tay tạm thời (TBD-SOC-002); sau này sinh từ `top_*.yml`. `top_fpga` hiện thực nguồn 0 UART, 1 GPIO, 2 TIMER, 5 SHA, 6 DMA; các nguồn còn lại nối 0.

## Trình tự lập trình

Trình tự bring-up của firmware (chi tiết khởi động ở BLK-BOOT-001):
1. Đọc `SYSCTRL.ID`, `VERSION`, `TARGET`, `RESET_CAUSE`; in lý do reset ra UART.
2. Khởi tạo stack ở SRAM, UART 115200, bảng vector.
3. Cấu hình `intmap` (bật nguồn 0…9) và bật các bit `mie` tương ứng trong Ibex.
4. Nạp khóa vào keyring (`KEY_*`, `KEY_CMD.load`), chờ `KEY_STATUS.busy = 0`.
5. Khởi tạo DMA và MAC (`MAC_ADDR`, `IP_ADDR`, `UDP_PORT`), bật `RX_EN`, `TX_EN`; bật cluster (`CTRL.en`, nguồn AXIS).
6. Vòng lặp: xử lý ngắt kết quả của cluster, cập nhật hash chain, gửi `RESULT`, cập nhật overlay VGA; ứng dụng sở hữu watchdog (bật và nạp lại).

## Kết nối thanh ghi với thiết kế

Mỗi IP tự kết nối thanh ghi của nó (`reg2hw`, `hw2reg`); mức SoC chỉ cung cấp `apb_req_t/apb_rsp_t` và ngắt.

## Hành vi truy cập bus

Lỗi giải mã (`DECERR`) khi truy cập địa chỉ không có slave. Cầu AXI→APB chuyển `PSLVERR` thành `SLVERR`. Truy cập APB không thẳng hàng hoặc `PSTRB` thiếu byte có thể bị IP từ chối (`PSLVERR`); chi tiết ở SPEC IP. Địa chỉ ngoài `addr_width` của một IP lặp lại trong cửa sổ 4 KB (UART).

## Thanh ghi DMA và MAC (tạm thời, đến khi có IP)

**DMA** (base `0x5001_0000`, slave AXI S4): thanh ghi khai báo trong `rtl/dma/dma_regs.yml` theo D94/D95 (sinh bằng reggen, không viết lại ở đây). Bố cục nhiều kênh cũ (`CH_CTRL`, `CH_DESC_PTR`…) bỏ cho tới khi làm scatter-gather.

**MAC** (base `0x5002_0000`): `0x00` `CTRL` ([0] `RX_EN`, [1] `TX_EN`, [2] `SPEED`, [3] `FB_EN`, [4] `ARP_EN`, [5] `PROMISC`); `0x04` `STATUS` (link, tốc độ); `0x08`/`0x0C` `MAC_ADDR_LO/HI` (mặc định `02:00:5E:00:00:01`); `0x10` `IP_ADDR` (mặc định `192.168.10.2`); `0x14` `UDP_PORT` (5000); `0x18` `PEER_IP` (`192.168.10.1`); `0x1C` `PEER_MAC_LO/HI`; `0x30`–`0x4C` bộ đếm (`RX_FRAMES`, `RX_BYTES`, `CRC_ERR`, `IP_ERR`, `DROP_PORT`, `DROP_OVF`, `SEQ_ERR`, `TX_FRAMES`); `0x80` `TX_LEN`; `0x84` `TX_CMD` W1S ([0] `SEND`); `0x88` `TX_STATUS`; `0x100`–`0x1FC` `TX_BUF`; `0x200` `MDIO_CMD`.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Truy cập địa chỉ không có slave (hoặc thiết bị không có trong cấu hình) | Crossbar trả `DECERR`; Ibex nhận lỗi qua `err` | Không (ngoại lệ truy cập của Ibex) | Không cần | – |
| ERR-002 | Ngoại vi APB trả `PSLVERR` | Cầu trả `SLVERR` cho master | Không | Theo IP | – |
| ERR-003 | Mất gói UDP (`offset` không liên tục hoặc `seq` nhảy) | Frame đánh dấu `LOST`, board gửi NACK, PC gửi lại cả frame | Ngắt MAC error (nguồn 9) | PC gửi lại | Bộ đếm `SEQ_ERR` về 0 |
| ERR-004 | Gói sai CRC, IP, cổng hoặc tràn FIFO RX | Bỏ gói, tăng `CRC_ERR`, `IP_ERR`, `DROP_PORT`, `DROP_OVF` | Ngắt MAC error | Đọc bộ đếm | Về 0 |
| ERR-005 | Watchdog hết `BITE` | `wdt_rst_o` lên, SYSCTRL tạo reset hệ thống, `RESET_CAUSE.wdt` đặt | Không (SoC reset) | Firmware đọc và xóa `RESET_CAUSE` | `RESET_CAUSE`, `SCRATCH` còn nguyên |
| ERR-006 | Giao dịch AXI của cầu JTAG trả lỗi | Cờ lỗi trong thanh ghi trạng thái của cầu, debugger đọc được | Không | Debugger xóa cờ | Về 0 |
| ERR-007 | Ảnh nạp qua UART sai CRC32 hoặc header | Bootloader từ chối và báo lỗi qua UART, không nhảy | Không | Nạp lại | – (BLK-BOOT-001) |
| ERR-008 | Message sai quy ước (`tkeep`, `mode`, keyslot) | Cluster trả kết quả `err = 1` đúng vị trí, không treo luồng | `ERR_FLAGS` của cluster | Firmware xóa cờ | – (BLK-SHA256CL-001) |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | LE của cluster (D107: `NumCores = 1`; D45 cũ: `NumCores = 4`) | ≤ 40% LE EP4CE22F17C6 (≤ 8 928) | FPGA, Quartus 24.1 | `fpga/de0-nano/synth_cluster/run.sh` | 26 893 LE (23,5%), 29 M9K (`results/syn_fpga/cluster_summary.csv`, commit `b456f41-dirty`) | Cứng |
| PPA-002 | Fmax `clk_sys` | ≥ 50 MHz (D27), Slow 85C | FPGA | Quartus STA | Cluster n4 70,82 MHz. Toàn SoC (`soc_40_dev`, `soc_40_demo`, `clk_sys` 40 MHz): **43,87 MHz**, slack setup +2,206 ns (`results/syn_fpga/soc_summary.csv`, commit `96d02b4-dirty`, Quartus 24.1std.0 Build 1077). **Chưa đạt 50 MHz**: Ibex độc lập 45,2 MHz (D100); cấu hình 50 MHz chưa chạy | Cứng (D27), chưa đạt |
| PPA-003 | Tổng LE và M9K của SoC FPGA | Trong ngân sách TBD-SOC-003 | FPGA | Quartus | **39 670 LE (34,65% của EP4CE115, 114 480 LE; số đo cũ, trước D107, chưa đo lại trên EP4CE22F17C6), 19 339 FF, 111 M9K, 2 MULT9** cả `soc_40_dev` và `soc_40_demo` (`results/syn_fpga/soc_summary.csv`, `soc_40_demo_hier.txt`); cụm SHA-256 chiếm 26 422 LE, 29 M9K | Mục tiêu |
| PPA-004 | Thông lượng hash cluster | `NumCores = 4` ≥ 3,5× `NumCores = 1` (64 đoạn) | Mô phỏng | cocotb (BLK-SHA256CL-001) | 3,806× (`results/sim/sha256_cluster/perf.csv`) | Cứng (IP) |
| PPA-005 | Thông lượng đường A, 720p30 và 1080p30 | Không mất gói (≥ 55 MB/s và ≥ 93 MB/s) | Board + PC | Bench và `sha_soc.py` | Chưa có | Mục tiêu |
| PPA-006 | Tăng tốc so với SHA phần mềm trên Ibex | Báo cáo cùng điều kiện (D15) | FPGA, Ibex `small` | `mcycle` so `PERF_CYCLES` | Engine: 6355 cycle/block phần mềm so 65 cycle/block phần cứng (97,8×; `results/`, D20); mức SoC chưa đo (cần board) | Mục tiêu |
| PPA-007 | Băng thông SDRAM | ≤ ≈ 203 / 260 MB/s | 100 MHz × 32 bit | Mô hình tính (mục 10.4) | Chưa đo | Mục tiêu |
| PPA-008 | Diện tích ASIC (µm²), công suất | TBD | SKY130, OpenLane2 | OpenLane2 | Chưa đo: hoãn sang physical design (D44) | – |

Các IP lẻ (UART, GPIO, TIMER, SYSCTRL, SYSDBG, `axi_xbar`, `axi_apb_bridge`, `dma`, `intmap`, `obi_axi_bridge`, `ibex_wrapper`, `axi_mem`) đã được tổng hợp Quartus riêng (`results/syn_fpga/ip_summary.csv`), và toàn SoC đã tổng hợp (`soc_summary.csv`). Timing chỉ ở góc Slow 1200mV 85C. Công suất chưa đo.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint` sạch: Verilator `-Wall`, Icarus elaborate, Verible. Wrapper và top viết bằng Emacs AUTO (`util/vauto.sh`); file dùng AUTO đặt tên `*_wrapper` trừ module `top:` của manifest (D56, kiểm bằng `ipgen validate`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `chip_de0nano` / `chip_sky130` | Pad, PLL (FPGA), đồng bộ reset, ánh xạ chân | – (đỉnh) | Mọi miền | Chân board |
| `top_fpga` / `top_asic` | Ghép lõi theo tham số cấu hình | `chip_*` / `u_top` | CLK-SYS | Cổng lõi |
| `ibex_wrapper` | Ibex + cầu OBI→AXI | `top_*` / `u_ibex` | CLK-SYS | AXI master M0, M1 |
| `axi_xbar` | Crossbar AXI4 tự viết (D85) | `top_*` / `u_xbar` | CLK-SYS | AXI |
| `apb_interconnect_wrapper` | Cầu AXI→APB và bộ giải mã (D83) | `top_*` / `u_apb` | CLK-SYS | AXI slave, APB master |
| `intmap` | Gom ngắt (D86) | `top_*` / `u_intmap` | CLK-SYS | APB, ngắt mức vào, `irq_fast_o` |
| `sha256_cluster`, `uart`, `gpio`, `timer`, `sysctrl`, `dma`, `axi_mem` (ROM, SRAM) | Các IP đã có | `top_*` | CLK-SYS | APB, AXIS, AXI |
| `hash_path_wrapper` | Chọn nguồn và chia luồng AXIS (TBD-SOC-007) | `top_*` | CLK-SYS | AXIS |
| `eth_mac_udp`, `sdram_ctrl`, `vga_ctrl`, `sd_host`, `spi_host` | IP chưa có | `top_*` | Xem mục 7 | AXI, AXIS, APB |
| `sysdbg` (cầu JTAG → AXI) | DTM + `dmi → AXI` + lớp TAP | `top_*` / `u_jtag` | `clk_tck` + CLK-SYS | JTAG, AXI master M3 |
| `prim_fifo_sync`, `prim_arb_rr`, `apb_pkg` | Linh kiện dùng chung (bộ nhớ dùng IP `axi_mem`, không còn `prim_rom`/`prim_ram`) | Nhiều nơi | CLK-SYS | – |

## Giả định tổng hợp

Theo D59: không dùng primitive riêng của Intel trong lõi (chỉ suy ra bộ nhớ); không latch, không tri-state; reset bất đồng bộ nhả đồng bộ theo `rst_sys_no`; CDC chỉ qua module đã đánh dấu; không dùng giá trị `initial` làm hành vi bắt buộc ngoài ROM/RAM. Mã vendor (Ibex, `pulp-platform/axi`) giữ nguyên kiểu upstream và nằm trong `vendor/`.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

| Mức | Công cụ | Nội dung |
|---|---|---|
| Mức IP | cocotb + Icarus/Verilator, mutation | Mỗi IP có test, vector chính thức, mutation 100% (CLAUDE.md quy tắc 3, 6) |
| Formal | SBY | Giao thức AXI4, AXIS, APB, FIFO, bộ phân xử |
| Hệ thống | Verilator + firmware C | Toàn SoC chạy bootloader và firmware, so log UART; cả `top_fpga` và `top_asic` (REQ-VER-001) |
| Ibex | Spike cosim (mã nguồn có sẵn, chưa build) | So từng lệnh nếu cần debug CPU |
| FPGA | SignalTap, UART, bộ đếm hiệu năng | Bring-up từng khối |
| ASIC | OpenLane2 | STA nhiều corner, DRC/LVS, antenna (sau D44) |

Các test mức SoC kế hoạch (TEST-SOC-*) ở dưới. Bộ test đã chạy thật của `top_fpga` là TEST-TS1…TS6 (BLK-TOPFPGA-001, mục 15) và chỉ phủ một phần: TEST-SOC-001 (truy cập ROM, SRAM, APB bằng Ibex; chưa quét M3 và vùng trống), TEST-SOC-003 (ngắt phần mềm, timer, nguồn 2 và 6; chưa quét mọi nguồn), TEST-SOC-006 (đường B: DMA từ SRAM, không có đường A). Các test còn lại chưa chạy:

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-SOC-001 | REQ-BUS-001, REQ-BUS-003, REQ-MEM-001, REQ-MEM-002, INV-001 | Từ Ibex và từ M3 đọc ID của mọi ngoại vi và slave; truy cập vùng trống | Giá trị đúng; vùng trống trả `DECERR`; lấy lệnh từ ROM qua M0 | Có định hướng | CFG-FPGA, CFG-ASIC |
| TEST-SOC-002 | REQ-BUS-002 | Ghi/đọc có `PSTRB` thiếu byte và truy cập không thẳng hàng qua cầu APB | `PSLVERR` thành `SLVERR` đúng | Có định hướng | Mọi |
| TEST-SOC-003 | REQ-IRQ-001 | Kích từng nguồn ngắt; Ibex đọc `mcause`, đọc trạng thái thô và mặt nạ của `intmap`, xóa tại nguồn; ngắt phần mềm | Đúng chỉ số `irq_fast_i`, mặt nạ chặn đúng, `irq_software_i` đặt và xóa được | Có định hướng | Mọi |
| TEST-SOC-004 | REQ-RST-001, INV-004 | Watchdog bite, reset mềm (khóa đúng và sai), `por`; kiểm `RESET_CAUSE`, `SCRATCH` | Reset đúng, cause đúng, scratch giữ | Có định hướng | Mọi |
| TEST-SOC-005 | REQ-FUNC-001, REQ-BUS-004 | Băm vector NIST CAVP, RFC 4231 qua đường C (CPU) | Khớp `hashlib` và `hmac` | Vector chính thức | Mọi |
| TEST-SOC-006 | REQ-FUNC-001 | Băm qua đường B (DMA từ SDRAM) và đường A (nguồn MAC mô hình) | Khớp mô hình | Có định hướng + ngẫu nhiên | CFG-FPGA |
| TEST-SOC-007 | REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-005, INV-002 | PC mô hình gửi frame giả qua UDP: SIGN rồi VERIFY; sửa, chèn, xóa, đảo frame | VERIFIED với frame đúng; TAMPERED hoặc LOST với frame sai; chuỗi `C_i` lệch đúng chỗ | Có định hướng | CFG-FPGA |
| TEST-SOC-008 | REQ-DBG-001, REQ-DBG-002, REQ-DBG-003 | Mô hình JTAG đọc/ghi SRAM và thanh ghi qua cầu; nạp chương trình giữ CPU ở reset; gây lỗi AXI; đặt bit yêu cầu reset khi bus bị treo giả lập; reset TAP | Đọc đúng, chương trình chạy sau thả reset, cờ lỗi đặt, `RESET_CAUSE.dm` đặt, reset TAP không reset SoC | Có định hướng | Mọi |
| TEST-SOC-009 | REQ-CFG-001, REQ-MEM-001, REQ-VER-001 | **Hoãn (D97).** Elaborate `top_fpga` và `top_asic`; chạy cùng firmware; truy cập MAC/SDRAM trên ASIC | Cả hai chạy; ASIC trả `DECERR` ở vùng vắng mặt | Có định hướng | Cả hai |
| TEST-SOC-010 | REQ-PERF-001, REQ-PERF-002, REQ-PERF-003 | Đo thông lượng hệ thống, tỉ lệ mất gói, tăng tốc so phần mềm | Số liệu vào `results/` | Đo | CFG-FPGA |
| TEST-SOC-011 | REQ-FUNC-004, INV-003 | Quét đọc toàn bộ địa chỉ keyring qua CPU và JTAG | Không đọc được khóa hay ipad/opad | Có định hướng | Mọi |
| TEST-SOC-012 | REQ-BUS-001 | Crossbar độc lập: quét tổ hợp tham số (số master/slave, `XbarBurstEn`, ID, outstanding); tổ hợp sai bị từ chối lúc elaborate | Mọi tổ hợp hợp lệ đúng giao thức, tổ hợp sai không elaborate được | Có định hướng + ngẫu nhiên | Mọi |

## Mô hình tham chiếu và vector chính thức

Mô hình SHA-256 và HMAC bằng Python (`dv/common/sha256_model.py`), vector NIST CAVP (ShortMsg, LongMsg, Monte), RFC 4231 và HMAC CAVP (`docs/references/test_vectors/`), mô hình Merkle hai tầng và hash chain của đồ án (D32); gói UDP dựng bằng `scapy`. Mô hình JTAG của `dv/sysdbg/jtag_scan.py`.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| SVA-001 | Formal (SBY) | Giao thức AXI4: VALID giữ ổn định tới READY, không mất beat, đếm burst đúng | REQ-BUS-001 |
| SVA-002 | Formal (SBY) | Giao thức APB4: `penable` sau `psel`, giữ ổn định | REQ-BUS-002 |
| COV-001 | Coverage | Mỗi cặp master × slave có giao dịch | REQ-BUS-001 |

Chưa có SVA và coverage nào (TBD-SOC-013).

## Mutation test

Mutation thực hiện ở mức IP (`make mutate IP=<ip>`, mỗi IP đã có 100% mutant bị bắt theo báo cáo của IP đó). Mutation của phần ghép nối `top_fpga` đã làm (12 mutant S1…S12, 11 không tương đương đều bị bắt; xem BLK-TOPFPGA-001 và mục Kết quả bên dưới, TBD-SOC-014).

## Kết quả

Nguồn: `results/sim/top_fpga/summary.csv` (Verilator 5.054, cấu hình n4 `NumCores = 4`, commit ghi trong file `96d02b4-dirty`, ngày 2026-12-19), chi tiết ở BLK-TOPFPGA-001 mục 15. Kết quả mức IP nằm ở `results/sim/<ip>/summary.csv`.

| Nội dung | Kết quả | Nguồn |
|---|---|---|
| Test mức SoC, bench `dev` (ROM chỉ bootloader): TS1 banner, TS2 nạp selftest qua UART, TS3 khối hỏng bị NAK, TS4 header sai magic | 4/4 PASS | `results/sim/top_fpga/summary.csv` (regress, 09:34:24) |
| Test mức SoC, bench `demo` (ROM có selftest nhúng): TS5 ứng dụng nhúng chạy selftest đầy đủ (DMA ba độ dài, ngắt phần mềm/timer 64 bit/nguồn 2/nguồn 6, GPIO) → `SELFTEST PASS`; TS6 `SW[0] = 1` ở lại bộ nạp | 2/2 PASS | như trên (regress, 09:44:04) |
| Mutation `top_fpga` (nối dây, bản đồ địa chỉ, slot APB, ngắt, reset/boot) | 11/11 mutant không tương đương bị bắt; S10 (DMA `arlen = 0`) là mutant tương đương ở mức SoC, đã gỡ | `summary.csv` (mutation, 10:56 và 10:57); `dv/top_fpga/top_fpga_mutants.yml` |
| Quartus toàn SoC (`chip_de0nano`, `clk_sys` 40 MHz) | 39 670 LE, 19 339 FF, 111 M9K, 2 MULT9; Fmax 43,87 MHz (Slow 85C), slack +2,206 ns | `results/syn_fpga/soc_summary.csv`, `soc_40_*_hier.txt` |
| Lint `make lint IP=top_fpga`, `IP=chip_de0nano` (chạy 2026-12-19, commit `128e21f`) | Sạch (Verilator `-Wall`, Verible; waiver có lý do) | Chạy lại khi soạn tài liệu, không ghi `results/` |

**Chưa kiểm chứng / chưa có:** chưa nạp board thật (ROM mô phỏng dựng với `BAUD = 1 562 500`, ROM bitstream dựng với `SYS_CLK_HZ` 40 MHz); ngắt UART và GPIO, `gpio_in`, watchdog reset, truy cập SDRAM giữ chỗ và slot APB 3…5 chưa có test mức SoC; SDRAM, MAC + UDP, VGA, SD, cầu JTAG → AXI chưa có RTL; công suất chưa đo; timing chỉ ở góc Slow 85C; chưa đo thông lượng hash mức SoC; chưa chạy cấu hình 50 MHz.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Chưa quyết (ASIC, sau D44); `rst_por_ni` phải ghi đè được khi quét (TBD của SYSCTRL) |
| Clock / reset khi test | Chưa quyết |
| Truy cập debug | Cầu JTAG → AXI (D80) là đường truy cập bring-up; phải khóa được (REQ-SEC-001) |
| Bộ nhớ | BIST cho macro SRAM ASIC: TBD |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` (nhánh PLL của `chip_de0nano`) | Sinh ra (`derive_pll_clocks`) từ `CLOCK_50` 20 ns | 25 ns (40 MHz đã đo; 50 MHz danh định D27 chưa đạt) | `derive_clock_uncertainty` | Đồng bộ | SDC sinh trong `fpga/de0-nano/synth_soc/run.sh` (BLK-CHIPDE0NANO-001) |
| `clk_eth_rx` | `enet_rx_clk` | Chính (từ PHY) | 8 ns (125 MHz) | TBD | Bất đồng bộ với CLK-SYS | Chưa có |
| `clk_tck` | TCK hoặc `sld_virtual_jtag` | Chính hoặc sinh ra | Chậm | TBD | Bất đồng bộ | Chưa có |

## Ngân sách timing giao tiếp

Bản FPGA: mọi chân ngoài (`KEY`, `SW`, `UART_RXD` vào; `LED`, `UART_TXD` ra) dùng `set_false_path`, không có input/output delay (BLK-CHIPDE0NANO-001); chưa phân tích đường tới hạn của lõi.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| EXC-001, EXC-002 (FPGA) | `set_false_path` | `KEY[*]`, `SW[*]`, `UART_RXD` (vào); mọi (ra) | – | Mọi; `LED[*]`, `UART_TXD` | – | Mọi | Đầu vào bất đồng bộ được đồng bộ bên trong; đầu ra không có ràng buộc ngoài. CDC của MAC/VGA/SDRAM sẽ khai báo khi có IP (TBD-SOC-015) |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | EP4CE22F17C6, Quartus Prime Lite 24.1; chân từ `fpga/de0-nano/DE0_Nano_pins.qsf`; PLL cho `clk_sdram`, `clk_vga`, `enet_gtx_clk` |
| ASIC (SKY130, OpenLane2) | `sky130_fd_sc_hd` corner tt 50 MHz; macro SRAM OpenRAM (D28, TBD chèn macro); 5 chân JTAG; làm sau lần chạy board đầu (D44) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật | Keyring và cluster là vùng tin cậy; firmware Ibex tin cậy; PC là bên không tin cậy | TEST-SOC-011 |
| Khóa HMAC | Không đi ra khỏi phần cứng sau khi nạp, không đọc ngược được (INV-003) | TEST-SOC-011 |
| Cổng JTAG → AXI | Đọc/ghi mọi slave nên đọc được SRAM, thanh ghi; **PHẢI** khóa được trên ASIC (REQ-SEC-001); cơ chế (cầu chì, thanh ghi khóa một lần, chân) chưa chọn | TBD-SOC-005 |
| Xác thực firmware | Bootloader có thể kiểm SHA-256/HMAC của ảnh bằng cluster (tùy chọn) | BLK-BOOT-001 |
| Xóa bí mật | Khóa trong bộ đệm xóa sau khi nạp (cluster); xóa bí mật trong lane khi reset: TBD của cluster | BLK-SHA256CL-001 |
| Độ tin cậy | Watchdog bark/bite cứu hệ thống treo; `RESET_CAUSE` cho phép phát hiện | TEST-SOC-004 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `sha256_cluster`, `hash_path_wrapper`, `dma`, `eth_mac_udp` | TEST-SOC-005, TEST-SOC-006 | Mô phỏng | CFG-FPGA, CFG-ASIC (đường C) | Mức cluster PASS (BLK-SHA256CL-001). Mức SoC: selftest (TEST-TS5, PASS) so digest với `hashlib` qua cụm và DMA (đường B từ SRAM); chưa theo vector NIST đầy đủ, chưa có đường A (MAC) |
| REQ-FUNC-002 | `sha256_cluster`, firmware | TEST-SOC-007 | Mô phỏng | CFG-FPGA | Mức cluster PASS; mức SoC chưa chạy |
| REQ-FUNC-003 | firmware, `eth_mac_udp`, `sha_soc.py` | TEST-SOC-007 | Mô phỏng + board | CFG-FPGA | Chưa chạy |
| REQ-FUNC-004 | keyring trong `sha256_cluster` | TEST-SOC-011 | Mô phỏng, rà soát | Mọi | Mức cluster PASS; mức SoC chưa chạy |
| REQ-FUNC-005 | firmware, `eth_mac_udp` | TEST-SOC-007 | Mô phỏng | CFG-FPGA | Chưa chạy |
| REQ-BUS-001 | `axi_xbar` (`u_xbar` trong `top_fpga`) | TEST-SOC-001, TEST-SOC-012, SVA-001 | Mô phỏng, formal | Mọi | RTL có (BLK-AXIXBAR-001, PASS mức IP); mức SoC: TEST-TS1…TS6 PASS; formal và quét tham số (TEST-SOC-012) chưa |
| REQ-BUS-002 | `apb_interconnect_wrapper` | TEST-SOC-001, TEST-SOC-002, SVA-002 | Mô phỏng, formal | Mọi | RTL có; mức SoC: slot 0, 1, 2, 6, 7, 8 truy cập đúng (TEST-TS1…TS5, mutant S5, S6 bị bắt); `PSTRB` thiếu byte (TEST-SOC-002) và slot 3…5 chưa kiểm; formal chưa |
| REQ-BUS-003 | `ibex_wrapper`, `axi_xbar` | TEST-SOC-001 | Mô phỏng | Mọi | PASS: lấy lệnh từ ROM qua M0 (TEST-TS1…TS6) |
| REQ-BUS-004 | `hash_path_wrapper`, `sha256_cluster` | TEST-SOC-005, TEST-SOC-006 | Mô phỏng | Mọi | Chưa chạy |
| REQ-MEM-001 | `axi_xbar`, `top_*` | TEST-SOC-001, TEST-SOC-009 | Mô phỏng | Cả hai | Bản đồ FPGA có và PASS (mutant S1, S2, S9 bị bắt); vùng vắng mặt trả `DECERR`/`SLVERR`: chưa test mức SoC; ASIC hoãn |
| REQ-MEM-002 | `axi_mem` (ROM, SRAM) | TEST-SOC-001 | Mô phỏng | Mọi | PASS: ROM 16 KB ở `0x0`, SRAM 64 KB ở `0x1000_0000` (TEST-TS1…TS6); ASIC (ROM 2 KB, SRAM 8 KB) hoãn |
| REQ-CLK-001 | `top_*`, `chip_*` | Rà soát, STA | Phân tích tĩnh | Mọi | Một miền `clk_sys` trong lõi; STA: Fmax 43,87 MHz ở 40 MHz (`results/syn_fpga/soc_summary.csv`); 50 MHz chưa đạt (D100) |
| REQ-RST-001 | `sysctrl` | TEST-SOC-004 | Mô phỏng | Mọi | Mức IP PASS (BLK-SYSCTRL-001); mức SoC: reset nguồn → banner (TEST-TS1) PASS; watchdog, reset mềm chưa kiểm ở mức SoC |
| REQ-IRQ-001 | `intmap`, `ibex_wrapper`, các ngoại vi nguồn ngắt | TEST-SOC-003 | Mô phỏng | Mọi | RTL có (BLK-INTMAP-001); mức SoC: ngắt phần mềm, timer 64 bit, nguồn 2 và 6 PASS trong TEST-TS5 (mutant S7, S8, S11, S12 bị bắt); UART, GPIO chưa kiểm |
| REQ-PERF-001 | `sha256_cluster`, `eth_mac_udp` | TEST-SOC-010, PPA-005 | Đo | CFG-FPGA | Mức cluster PASS (3,806×); mức SoC chưa đo |
| REQ-PERF-002 | toàn hệ thống | TEST-SOC-010, PPA-005 | Đo | CFG-FPGA | Chưa đo |
| REQ-PERF-003 | Ibex, cluster | TEST-SOC-010, PPA-006 | Đo | CFG-FPGA | Mức engine đã đo; mức SoC chưa |
| REQ-CFG-001 | `top_*` | TEST-SOC-009 | Rà soát + mô phỏng | Cả hai | `top_fpga` có; `top_asic` chưa (hoãn, D97) |
| REQ-CFG-002 | RTL lõi | `make lint`; cổng Yosys (TBD-SOC-004) | Lint, tổng hợp | Mọi | Lint PASS mức IP và mức SoC (`top_fpga`, `chip_de0nano`, chạy 2026-12-19); cổng Yosys chưa có |
| REQ-DBG-001 | `sysdbg` (cầu JTAG → AXI) | TEST-SOC-008 | Mô phỏng | Mọi | `sysdbg_dtm` PASS mức IP; `dmi → AXI` chưa có |
| REQ-DBG-002 | `sysdbg`, `sysctrl` | TEST-SOC-008 | Mô phỏng | Mọi | `rst_cpu_no` và thanh ghi giữ CPU đã có trong SYSCTRL; cầu JTAG → AXI chưa có nên chưa kiểm nạp qua JTAG |
| REQ-DBG-003 | `sysdbg`, `sysctrl` | TEST-SOC-008 | Mô phỏng | Mọi | Chưa có RTL cầu JTAG (D88); `top_fpga` nối `ndmreset_i = 0` |
| REQ-BOOT-001 | BootROM, bootloader | TEST-BOOT-* (BLK-BOOT-001); TEST-TS1…TS6 | Mô phỏng | Mọi | Mức SoC PASS: banner, nạp UART, NAK, header sai, ứng dụng nhúng, `SW[0]` (BLK-TOPFPGA-001, `results/sim/top_fpga/summary.csv`); mutant S4 bị bắt |
| REQ-PPA-001 | `sha256_cluster`, `top_fpga` | PPA-001, PPA-003 | Quartus | CFG-FPGA | Cluster 26 893 LE đạt ≤ 25% (cluster độc lập); toàn SoC 39 670 LE (34,65%), 111 M9K (`results/syn_fpga/soc_summary.csv`) |
| REQ-PPA-002 | `top_fpga` | PPA-002 | Quartus STA | CFG-FPGA | **Chưa đạt 50 MHz**: SoC 43,87 MHz (đạt ở 40 MHz, slack +2,206 ns); Ibex độc lập 45,2 MHz; cluster 70,82 MHz |
| REQ-SEC-001 | `sysdbg`, `chip_sky130` | TBD-SOC-005 | Chưa quyết | CFG-ASIC | Chưa có |
| REQ-VER-001 | Mọi IP, bench SoC | TEST-SOC-009 | Rà soát + mô phỏng | Cả hai | Bench SoC `top_fpga` có (6 test, mutation 11/11); `top_asic` hoãn; IP có bộ file và mutation theo từng SPEC |
| REQ-VER-002 | `results/` | Rà soát | Rà soát | Mọi | Áp dụng liên tục |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | PC gửi gói đúng thứ tự và tốc độ đủ; mất gói được bù bằng gửi lại cả frame | Thông lượng video | Mở |
| ASM-002 | Giả định | `rst_por_ni` nhả đồng bộ (do `chip_*` bảo đảm) | Reset | Đã chốt (D70) |
| ASM-003 | Giả định | Nguồn reset (`wdt_rst_i`, yêu cầu reset của cầu JTAG) tự hạ khi bị reset | Không kẹt reset | Cần kiểm khi ghép (BLK-SYSCTRL-001) |
| DEP-001 | Phụ thuộc | Không còn: crossbar và cầu AXI→APB tự viết (D85) | REQ-BUS-001 | Tự viết; cần formal giao thức AXI |
| DEP-002 | Phụ thuộc | Ibex (vendor); `intmap` tự viết (D86) | FEAT-001, REQ-IRQ-001 | Ibex có; `intmap` có (BLK-INTMAP-001) |
| DEP-003 | Phụ thuộc | Quartus 24.1, Verilator 5.054, Icarus 13.0, cocotb, pandoc + typst (`tools/versions.yml`) | Mọi | Đã cố định (D23) |
| D7, D13, D107 | Quyết định | Board DE0-Nano (EP4CE22F17C6); PDK SKY130 | Công nghệ | Đã chốt |
| D8, D10, D14–D17 | Quyết định | MAC + UDP tự viết; ba chế độ dữ liệu; phân loại ngoại vi; chỉ SHA-256; CLI; webcam | Phạm vi ứng dụng | Đã chốt |
| D12, D31 | Quyết định | AXI4 + AXIS + APB; viện dẫn đúng IHI0022 Issue H.c, IHI0051 Issue B | Bus | Đã chốt |
| D19, D85 | Quyết định | SDRAM controller tự viết; crossbar ban đầu vendor (D19) nay tự viết (D85) | Bus, bộ nhớ | Đã chốt |
| D22–D25 | Quyết định | Đặt tên, manifest, thanh ghi | Hạ tầng | Đã chốt |
| D26–D28 | Quyết định | Ibex `small`; cluster 4 KB, một clock 50 MHz; `tuser`, SRAM ASIC, UDP checksum | Kiến trúc | Đã chốt (D28 mục 3 đã thay bằng D78) |
| D33, D43 | Quyết định | Thanh ghi APB dùng reggen; cluster ở `0x4000_7000` | Bus | Đã chốt |
| D37 | Quyết định | Ba đường vào cluster A, B, C | Luồng dữ liệu | Đã chốt |
| D44 | Quyết định | RTL → DV → FPGA chạy trước, xong mới physical design | Thứ tự | Đã chốt |
| D45 | Quyết định | Cluster `NumCores = 4` ≤ 25% LE | PPA | Đã chốt |
| D46 | Quyết định | Bỏ hoãn lệnh key trong cluster | Cluster | Đã chốt |
| D49–D52 | Quyết định | UART, GPIO, TIMER, SYSCTRL (kèm bộ reset, watchdog bark/bite) | Ngoại vi | Đã chốt |
| D55 | Quyết định | Hợp đồng chung của ngoại vi APB | Tích hợp | Đã chốt |
| D56, D57 | Quyết định | Hậu tố `_wrapper`; vendor khi chỉ cần bọc wrapper, cần thêm cầu/logic thì tự viết | Quy tắc | Đã chốt |
| D58 | Quyết định | GPIO giữ tự thiết kế | GPIO | Đã chốt |
| D59 | Quyết định | Một SoC cho FPGA và ASIC | Kiến trúc | Đã chốt |
| D77 | Quyết định | Không flash NOR trên FPGA; ROM + UART | Khởi động | Đã chốt |
| D78 | Quyết định | Mục tiêu chạy board trước; hai mạng bus AXI và APB; cổng lệnh Ibex qua M0 | Kiến trúc | Đã chốt |
| D83 | Quyết định | Tên `axi_interconnect`, `apb_interconnect` | Bus | Đã chốt |
| D84 | Quyết định | Ibex vendor + cầu OBI→AXI tự viết + `ibex_wrapper` AUTO | CPU | Đã chốt |
| D86 | Quyết định | Bỏ PLIC/CLINT; `intmap` gom ngắt | Ngắt | Đã chốt |
| D87, D88 | Quyết định | SYSCTRL giữ CPU ở reset (`rst_cpu_no`); cầu JTAG có bit yêu cầu reset | Reset, debug | Đã chốt |
| D89 | Quyết định | DMA làm trước lần chạy board đầu | Thứ tự | Đã chốt |
| D90 | Quyết định | `intmap` vào `irq_fast_i`; crossbar tự viết cấu hình hóa bằng tham số | Ngắt, bus | Đã chốt |
| D91 | Quyết định | `irq_timer_i` từ TIMER ghép 64 bit (TIMER0 + TIMER1) | Ngắt, TIMER | Đã chốt |
| D92–D96 | Quyết định | Reset JTAG xung tự xóa; crossbar round-robin + một slave mỗi hướng; DMA tối giản; thanh ghi DMA ở S4 qua reggen; BFM `cocotbext-axi` | Debug, bus, DMA, DV | Đã chốt |
| D79, D80 | Quyết định | ASIC có 5 chân JTAG; debug bằng cầu JTAG → AXI master, không Debug Module | Debug | Đã chốt |
| TBD-SOC-001 | Chưa quyết | Tải RISC-V ISA (unprivileged, privileged) và Cyclone IV Device Handbook vào `docs/references/` | Tài liệu chuẩn | Trước khi viết `intmap` và firmware |
| TBD-SOC-002 | Một phần | Manifest `rtl/top_fpga/top_fpga.yml` đã có (tham số, clock, reset, giao tiếp). Còn lại: sinh bản đồ địa chỉ, bảng ngắt, bảng cổng từ `top_*.yml` (hiện nằm cứng trong `top_fpga.sv` và `fw/common/soc_map.h`, CLAUDE.md quy tắc 2) | Một nguồn duy nhất | Khi có generator |
| TBD-SOC-003 | Một phần | Đã tổng hợp toàn SoC: 39 670 LE, 111 M9K (PPA-003). Còn lại: chốt ngân sách LE/M9K (có thể giảm GPIO `gpio_filter` 1 382 LE, cụm SHA-256) | PPA | Khi cần giảm LE |
| TBD-SOC-004 | Chưa quyết | Cổng kiểm tra Yosys "sẵn sàng cho ASIC" (đề xuất trong D59) | REQ-CFG-002 | Chờ người dùng |
| TBD-SOC-005 | Chưa quyết | Cơ chế khóa cổng JTAG trên ASIC | REQ-SEC-001 | Khi làm ASIC |
| TBD-SOC-006 | Một phần (D95) | DMA: thanh ghi ở `rtl/dma/dma_regs.yml` qua reggen, cổng S4 qua `axi_apb_bridge`; MAC: `rtl/mac/mac_regs.yml` khi viết IP | Một nguồn duy nhất | Khi làm MAC |
| TBD-SOC-007 | Chưa quyết | Có tách `hash_path_wrapper` không | Kiến trúc | Plan mode ghép SoC |
| TBD-SOC-009 | Chưa quyết | Số yêu cầu chờ tối đa của cầu OBI→AXI (hiện một giao dịch outstanding, D84); độ trễ đọc ROM và SRAM đo ở mức SoC | Hiệu năng Ibex | Khi đo hiệu năng trên board |
| TBD-SOC-010 | Đã chốt (D88, D92) | Cầu JTAG có một bit yêu cầu reset nối `ndmreset_i` (REQ-DBG-003), xung tự xóa 1 chu kỳ `clk_sys` | SYSCTRL | Khi làm cầu |
| TBD-SOC-011 | Đã cài (D87) | SYSCTRL có thanh ghi giữ CPU ở reset và cổng `rst_cpu_no` (nối vào Ibex trong `top_fpga`); chưa kiểm nạp qua JTAG vì chưa có cầu | REQ-DBG-002 | – |
| TBD-SOC-012 | Chưa quyết | Đo tốc độ gửi UDP của Python (≈ 40 000 gói/s) | PERF | Sớm |
| TBD-SOC-013 | Chưa quyết | SVA và coverage mức SoC | Kiểm chứng | Nếu cần |
| TBD-SOC-014 | Đã làm cho `top_fpga` | Mutation cho phần ghép nối: 12 mutant, 11 bị bắt, S10 tương đương (BLK-TOPFPGA-001) | Kiểm chứng | – |
| TBD-SOC-015 | Một phần | SDC FPGA sinh trong `run.sh` (một clock, `set_false_path` chân ngoài). Còn lại: exception CDC của MAC/VGA/SDRAM khi có IP; SDC ASIC | Timing | Khi có IP mới |
| TBD-SOC-016 | Đã cài (D91) | TIMER có chế độ 64 bit ghép `TIMER0` (thấp) và `TIMER1` (cao), cổng `irq_timer_o` nối `irq_timer_i` của Ibex; đã kiểm trong TEST-TS5 (timer 64 bit) | Ngắt | – |
| TBD-SOC-017 | Đã cài (D90) | Crossbar `axi_xbar` cấu hình hóa bằng tham số (số master/slave, burst, ID, outstanding); round-robin và quy tắc thứ tự (D93); BLK-AXIXBAR-001 | Bus | – |
| TBD-SOC-018 | Một phần (D94) | Lần chạy đầu: một kênh, `MEM2STREAM`, không SG. Còn mở: nhiều kênh, scatter-gather, `MEM2MEM`, `STREAM2MEM` | DMA | Sau lần chạy board đầu |
| TBD-SOC-019 | Một phần | Đã có số đo toàn SoC (39 670 LE, 34,65% của EP4CE115 trước D107; chưa đo trên EP4CE22); chưa quyết có tối ưu cluster hay không (D45 giữ nguyên) | PPA | Khi cần giảm LE |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| AXI4, AXIS, APB | Giao thức bus của AMBA: AXI4 (bus chính), AXI4-Stream (luồng dữ liệu), APB4 (ngoại vi) |
| OBI | Open Bus Interface, giao diện của Ibex (`req/gnt/rvalid`) |
| DMI, DTM | Debug Module Interface; Debug Transport Module (RISC-V Debug Spec) |
| SBA | System Bus Access (không dùng sau D80) |
| TAP | Test Access Port, máy trạng thái JTAG IEEE 1149.1 |
| HMAC | Hash-based Message Authentication Code (FIPS 198-1) |
| ipad, opad | Hằng số đệm khóa của HMAC; cluster giữ trạng thái đã nén của khóa XOR với chúng |
| Merkle hai tầng | Băm từng đoạn 4 KB (leaf), rồi băm các digest (root) (D32) |
| hash chain | `C_i = SHA256(C_{i-1} ‖ frame_id_i ‖ D_i)` |
| `NumCores` | Số engine SHA trong cluster |
| INTMAP | IP gom ngắt mức vào `irq_fast_i` của Ibex và cấp ngắt phần mềm (D86) |
| `rst_por_ni`, `rst_sys_no` | Reset nguồn; reset hệ thống do SYSCTRL tạo |
| M9K | Khối nhớ 9 Kbit của Cyclone IV |
| DECERR | Lỗi AXI do địa chỉ không thuộc slave nào |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21) và khung BLK (`docs/templates/blk/BLK_TEMPLATE.md`).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
