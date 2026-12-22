---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "top_fpga"
subtitle: "Lõi SoC cho FPGA: Ibex, axi_xbar, BootROM, SRAM, mạng APB, ngoại vi, DMA và cụm SHA-256"
doc_id: "BLK-TOPFPGA-001"
version: "0.2"
date: "2026-12-22"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "top_fpga"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/top_fpga/top_fpga.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho top_fpga (ghép SoC, D101): bản đồ địa chỉ, slot APB, ngắt, reset, tài nguyên Quartus của toàn SoC, kết quả 6 test mức SoC và mutation 11/11"
  - version: "0.2"
    date: "2026-12-22"
    author: "Phạm Chí Đạt"
    change: "Master M3 là cầu JTAG → AXI (sysdbg_dtm + dmi_axi, D109); thêm cổng quét jtag_*, ndmreset tới SYSCTRL, test TJ1, TJ2"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `top_fpga` (lõi SoC dùng cho FPGA). Hợp đồng cấp hệ thống nằm ở `docs/system/soc_spec.md` (BLK-SOC-001); tài liệu này chỉ nêu những gì `top_fpga` đã hiện thực và đã kiểm.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-TS*` test mức SoC (TS1…TS6) · `MUT` mutant (S1…S12) · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`top_fpga` là lõi của SoC, dùng chung cho mọi đích (D59): nó ghép các IP đã có thành một hệ thống chạy được và **không** chứa pad, PLL hay chân board (các thứ đó nằm ở `chip_de0nano`, BLK-CHIPDE0NANO-001). Cổng ngoài chỉ có clock hệ thống, reset nguồn, `boot_sel_i`, UART0, GPIO 32 vào / 32 ra, cổng quét JTAG di động `jtag_*` và hai tín hiệu trạng thái (`core_sleep_o`, `rst_sys_no_o`).

Hành vi quan sát được:

- **Bus AXI4:** bốn master (M0 cổng lệnh Ibex, M1 cổng dữ liệu Ibex, M2 kênh đọc của DMA, M3 cầu JTAG → AXI gồm `sysdbg_dtm` + `dmi_axi`, D109) đi vào `axi_xbar`; năm slave theo bản đồ địa chỉ: S0 BootROM, S1 SRAM, S2 chỗ giữ SDRAM (`axi_null_slave`, mọi truy cập trả `SLVERR`), S3 vùng APB, S4 thanh ghi DMA.
- **Mạng APB:** `apb_interconnect_wrapper` (cầu AXI → APB và bộ giải mã) chia vùng 1 MB thành chín slot 4 KB: UART, GPIO, TIMER, ba slot chưa có IP (trả `pslverr`), SYSCTRL, cụm SHA-256, INTMAP.
- **Ngắt:** năm nguồn mức (UART, GPIO, TIMER, cụm SHA-256, DMA) vào `intmap`; `intmap` cấp `irq_fast_i` và `irq_software_i` cho Ibex; TIMER cấp `irq_timer_i`.
- **Reset:** SYSCTRL tạo `rst_sys_no` cho toàn SoC và `rst_cpu_no` cho Ibex (có thể giữ CPU ở reset).
- **Dữ liệu SHA:** DMA đọc bộ nhớ (M2) và đẩy AXI4-Stream vào cụm SHA-256; CPU cũng có thể ghi qua APB.
- **Khởi động:** Ibex lấy lệnh đầu tại `0x0000_0080` từ BootROM (`boot_addr_i = 0x0000_0000`); bootloader chọn nạp UART hoặc chạy ứng dụng nhúng theo `boot_sel_i`.

**Bao gồm:** nối dây các IP, bản đồ địa chỉ, giải mã slot APB, gom ngắt, nối reset, hai module nhỏ của riêng top (`axi_null_slave`, `apb_interconnect_wrapper`). **Không bao gồm:** bên trong từng IP (SPEC riêng của IP đó); PLL, pad, chân board (`chip_de0nano`); SDRAM controller, MAC + UDP, VGA, SD, SPI0 và cầu JTAG → AXI (chưa có IP, nên slot hoặc master tương ứng là chỗ giữ); phần ASIC (`top_asic`, hoãn theo D97).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V (Ibex RV32IMC, cấu hình `small`, D26) + cụm SHA-256 (`NumCores = 4` mặc định của `top_fpga`; `chip_de0nano` đặt 1, D107); bản FPGA (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7), Quartus Prime Lite 24.1; ASIC hoãn (D97) |
| Chế độ hoạt động và tải | Một clock `clk_i`; `chip_de0nano` cấp 40 MHz (PLL 50 × 4 / 5). Mục tiêu ban đầu 50 MHz (D27) chưa đạt vì Fmax của Ibex độc lập chỉ 45,2 MHz (D100) |
| Bối cảnh bảo mật / đặc quyền | Không có kiểm quyền ở mức bus (`AxPROT` đi qua nhưng không ai kiểm); keyring nằm trong cụm SHA-256 |
| Phụ thuộc bên ngoài | `chip_de0nano` cấp `clk_i`, `rst_por_ni` (nhả đồng bộ), `pll_locked_i`, `boot_sel_i`; mã vendor Ibex (`vendor/ibex`) qua `ibex_wrapper`; firmware ROM (`fw/`) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Crossbar AXI4 4 master × 5 slave với bản đồ địa chỉ cố định | Bắt buộc | Luôn có | REQ-MAP-001, REQ-BUS-001, REQ-BUS-002 |
| FEAT-002 | BootROM (S0) và SRAM (S1) kích thước theo tham số | Bắt buộc | Luôn có | REQ-MAP-001, REQ-CFG-001 |
| FEAT-003 | Chỗ giữ SDRAM `axi_null_slave` (S2) trả `SLVERR` | Bắt buộc | Luôn có | REQ-MAP-002 |
| FEAT-004 | Mạng APB chín slot 4 KB; slot chưa có IP trả `pslverr` | Bắt buộc | Luôn có | REQ-APB-001 |
| FEAT-005 | Gom ngắt qua `intmap`, `irq_timer` từ TIMER | Bắt buộc | Luôn có | REQ-IRQ-001 |
| FEAT-006 | Reset hệ thống và reset CPU do SYSCTRL tạo | Bắt buộc | Luôn có | REQ-RST-001 |
| FEAT-007 | Đường dữ liệu DMA → cụm SHA-256 (M2) | Bắt buộc | Luôn có | REQ-BUS-001 |
| FEAT-008 | Chọn khởi động bằng `boot_sel_i` | Bắt buộc | Luôn có | REQ-BOOT-001 |
| FEAT-009 | UART0 và GPIO 32/32 ra cổng ngoài | Bắt buộc | Luôn có | REQ-IO-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001, 002 | Ibex lấy lệnh từ ROM, chạy bootloader và ứng dụng từ SRAM | Địa chỉ ROM tại 0, SRAM tại `0x1000_0000` | ROM 16 KB, SRAM 64 KB | CPU không khởi động, ngăn xếp mất | REQ-MAP-001 | D77, D101 |
| FEAT-003 | Giữ nguyên bản đồ địa chỉ khi SDRAM xuất hiện | Truy cập nhầm không treo bus | `SLVERR` | Treo bus khi firmware chạm vùng SDRAM | REQ-MAP-002 | D101 |
| FEAT-004, 005 | Firmware cấu hình ngoại vi và nhận ngắt | Địa chỉ slot cố định, nguồn ngắt cố định | Slot 4 KB, 15 nguồn ngắt | Firmware đọc sai thanh ghi, ngắt về nhầm | REQ-APB-001, REQ-IRQ-001 | D83, D86, D90 |
| FEAT-006 | Watchdog và reset mềm khởi động lại SoC, nạp qua JTAG giữ CPU | `rst_cpu_no` tách khỏi `rst_sys_no` | `ResetCycles` 16 | CPU chạy khi chưa nạp xong | REQ-RST-001 | D52, D87 |
| FEAT-007 | Băm video bằng DMA thay vì CPU chép | M2 đọc SRAM, AXIS vào cụm | Burst 16 beat | CPU bận, thông lượng thấp | REQ-BUS-001 | D89, D94 |
| FEAT-008 | Demo độc lập hoặc phát triển qua UART | `SW[0]` | 1 = ở lại bộ nạp, 0 = chạy ứng dụng nhúng | Không chọn được chế độ | REQ-BOOT-001 | D77, D81 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0022 Issue H.c (AMBA AXI4), `docs/references/specs/IHI0022Hc_amba_axi_ace_protocol_spec.pdf` | Mã phản hồi `RESP`, bắt tay `VALID`/`READY` ở các cổng của top | Quy định hành vi giao thức; `axi_xbar` và các slave tự chịu trách nhiệm chi tiết. Chưa đối chiếu từng điều khoản (TBD-001) |
| REF-002 | ARM IHI 0024 Issue E (AMBA APB4), `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | `PSLVERR`, `PREADY` của slot không có ngoại vi | Như trên |
| REF-003 | Terasic DE0-Nano User Manual v1.9, `docs/references/manuals/DE0-Nano_User_Manual_v1.9.pdf` | `SW[0]`, UART (header GPIO_0, cần USB-UART ngoài) (qua `chip_de0nano`) | Chỉ tham chiếu gián tiếp; chân board ở BLK-CHIPDE0NANO-001 |
| REF-004 | `docs/system/soc_spec.md` (BLK-SOC-001) | Bản đồ địa chỉ (mục 11.1), nguồn ngắt, reset | Hợp đồng cấp hệ thống; `top_fpga` là hiện thực |
| REF-005 | `docs/system/boot_spec.md` (BLK-BOOT-001) | Chọn nguồn khởi động, `boot_sel` | Hợp đồng firmware khởi động |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (REF-001, REF-002) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D59, D78, D83, D84, D86, D87, D90, D93–D95, D97, D100, D101, D105) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22). Với bản đồ địa chỉ và nguồn ngắt: BLK-SOC-001 là hợp đồng hệ thống, tài liệu này là hiện thực; khi khác nhau thì giải bằng một quyết định.
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/top_fpga/top_fpga.yml` (D24). Bảng trong tài liệu phải khớp manifest.
5. Thanh ghi: `top_fpga` không có thanh ghi riêng; thanh ghi của từng IP khai báo ở `rtl/<ip>/<ip>_regs.yml` (D25).
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

Ngoại lệ tạm: bản đồ địa chỉ và bảng nguồn ngắt hiện nằm cứng trong `top_fpga.sv` và được viết lại trong tài liệu này, chưa sinh từ `top_fpga.yml` (TBD-002; CLAUDE.md quy tắc 2).

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4 | IHI0022 Issue H.c, dữ liệu 32 bit | Nối master với slave qua `axi_xbar` | ID master 4 bit, ID slave 6 bit; INCR; `MaxOutstanding = 4` | Ibex và cầu JTAG không phát `AxLOCK`, `AxCACHE` (nối 0); chưa kiểm tuân thủ bằng formal |
| AMBA APB4 | IHI0024 Issue E | Cầu AXI → APB là requester, ngoại vi là completer | `PSTRB`, `PSLVERR` | Slot 3, 4, 5 trả `pslverr = 1` với `pready = 1` |
| AMBA AXI4-Stream | IHI0051 Issue B | DMA là nguồn, cụm SHA-256 là sink (nối trực tiếp, không qua crossbar) | `tuser` 53 bit | Không có |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-MAP-001 | Bản đồ địa chỉ **PHẢI** là: S0 BootROM `0x0000_0000` (kích thước `RomWords × 4`), S1 SRAM `0x1000_0000` (`SramWords × 4`), S2 SDRAM `0x8000_0000` (128 MB), S3 vùng APB `0x4000_0000` (1 MB), S4 thanh ghi DMA `0x5001_0000` (64 KB). Mặt nạ S0, S1 lấy từ kích thước tham số. | D78, D95, D101; REF-004 | Mọi cấu hình | Mô phỏng: TEST-TS1…TS5; mutant S1, S2, S9 |
| REQ-MAP-002 | Mọi truy cập vào S2 **PHẢI** được `axi_null_slave` trả `SLVERR` đủ số beat (đọc: dữ liệu 0, `rlast` ở beat cuối; ghi: nuốt W tới `wlast` rồi B) và **PHẢI NOT** làm treo bus. | D101 | Mọi cấu hình | **Chưa kiểm ở mức SoC** (TBD-005) |
| REQ-BUS-001 | Bốn master **PHẢI** nối đúng: M0 = cổng lệnh Ibex, M1 = cổng dữ liệu Ibex, M2 = kênh đọc của DMA (kênh ghi nối 0, `bready = 1`), M3 = cầu JTAG → AXI (`dmi_axi`, D109). | D78, D84, D94, D109 | Mọi cấu hình | Mô phỏng: TEST-TS1…TS5 (CPU, DMA), TEST-TJ1, TJ2 (M3) |
| REQ-BUS-002 | Độ rộng ID master `IdWidth = 4`; ID phía slave `SlvIdWidth = IdWidth + $clog2(4) = 6` **PHẢI** được dùng cho mọi slave (`axi_mem`, `axi_null_slave`, `apb_interconnect_wrapper`, `dma`). | D93 | Mọi cấu hình | Elaborate + lint; mô phỏng TEST-TS1…TS5 |
| REQ-APB-001 | Slot APB **PHẢI** là: 0 UART, 1 GPIO, 2 TIMER, 3 SPI*, 4 SD*, 5 VGA*, 6 SYSCTRL, 7 `sha256_cluster`, 8 INTMAP; mỗi slot 4 KB; slot 3, 4, 5 (\* chưa có IP) **PHẢI** trả `pready = 1`, `pslverr = 1`, `prdata = 0`. | D83, D95; REF-004 | Mọi cấu hình | Mô phỏng: TEST-TS1…TS5; mutant S5, S6. Slot 3…5: **chưa kiểm** (TBD-005) |
| REQ-IRQ-001 | Nguồn ngắt `intmap` **PHẢI** là: 0 UART, 1 GPIO, 2 TIMER (`irq_o`), 5 cụm SHA-256, 6 DMA, các bit còn lại 0; `irq_fast_o` nối `irq_fast_i`, `irq_software_o` nối `irq_software_i`, `irq_timer_o` của TIMER nối `irq_timer_i` của Ibex; `debug_req_i = 0`. | D86, D90, D91 | Mọi cấu hình | Mô phỏng: TEST-TS5 (selftest ngắt phần mềm, timer 64 bit, nguồn 2, nguồn 6); mutant S7, S8, S11, S12. UART, GPIO: **chưa kiểm** (TBD-005) |
| REQ-RST-001 | SYSCTRL (nhận `rst_por_ni`) **PHẢI** tạo `rst_sys_no` cho mọi khối trừ chính nó và `rst_cpu_no` cho Ibex; `wdt_rst_o` của TIMER **PHẢI** nối `wdt_rst_i` của SYSCTRL; `ndmreset_i = 0` (cầu JTAG chưa có). | D52, D87 | Mọi cấu hình | Mô phỏng: TEST-TS1 (reset rồi banner); watchdog: **chưa kiểm ở mức SoC** (TBD-005) |
| REQ-CLK-001 | Toàn lõi **PHẢI** chạy một miền clock `clk_i`; không có CDC trong `top_fpga`. | D27, D59 | Mọi cấu hình | Rà soát; Quartus STA (PPA-002) |
| REQ-BOOT-001 | `boot_sel_i` **PHẢI** nối `boot_sel_i` của SYSCTRL; `boot_addr_i` của Ibex **PHẢI** bằng `0x0000_0000`. Ở `chip_de0nano`, `boot_sel_i = SW[0]`: 1 = ở lại bộ nạp UART, 0 = chạy ứng dụng nhúng nếu hợp lệ (không hợp lệ thì vẫn vào bộ nạp). | D77, D81; REF-005 | Mọi cấu hình | Mô phỏng: TEST-TS5, TS6; mutant S4 |
| REQ-IO-001 | UART0 (`uart_rx_i`, `uart_tx_o`) và GPIO (`gpio_in_i[31:0]`, `gpio_out_o[31:0]`) **PHẢI** nối tới slot 0 và slot 1. | D49, D50 | Mọi cấu hình | Mô phỏng: TEST-TS1…TS5 (UART), TS5 (GPIO ghi và đọc lại `DATA_OUT_RB`); mutant S3. `gpio_in` **chưa kiểm** (TBD-005) |
| REQ-CFG-001 | `RomWords` và `SramWords` **PHẢI** là lũy thừa 2; vi phạm **PHẢI** gây `$error` lúc elaborate. | D101 | Mọi cấu hình | Rà soát RTL (`g_bad_size`); **chưa có test cấu hình sai** (TBD-006) |
| REQ-PPA-001 | Toàn SoC (`NumCores = 4`) **PHẢI** vừa EP4CE22F17C6 với ngân sách LE/M9K được báo cáo kèm commit và tool. | D45, D100 | FPGA | Quartus: PPA-001 |
| REQ-PPA-002 | Fmax của `clk_sys` **PHẢI** lớn hơn tần số clock cấu hình (Slow 1200mV 85C). Mục tiêu D27 là 50 MHz; cấu hình đã đo là 40 MHz. | D27, D100 | FPGA | Quartus STA: PPA-002 |
| REQ-VER-001 | Mỗi nhóm test mức SoC **PHẢI** chạy bằng firmware thật của đồ án (bootloader và selftest) trên RTL thật. | CLAUDE.md quy tắc 6 | Verilator | TEST-TS1…TS6 |
| REQ-VER-002 | Phần nối dây **PHẢI** có mutation test; mutant không tương đương **PHẢI** bị bắt. | CLAUDE.md quy tắc 6 | Verilator | MUT-S1…S12 |
| REQ-VER-003 | `make lint IP=top_fpga` **PHẢI** sạch; mỗi waiver có lý do. | CLAUDE.md quy tắc 5 | Mọi | `lint/top_fpga.vlt` |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-DEV | FEAT-001…009; ROM chỉ chứa bootloader (`rom_dev.hex`), `NumCores` theo tham số (`chip_de0nano`: 1) | Không có | AXI 32 bit, APB 32 bit | Phát triển: nạp chương trình qua UART (`SW[0] = 1`) | Mô phỏng bench `dev` (TS1…TS4); Quartus `soc_40_dev` |
| CFG-DEMO | như CFG-DEV; ROM chứa bootloader và ứng dụng nhúng selftest (`rom_demo.hex`) | Không có | như trên | Demo độc lập (`SW[0] = 0` chạy ngay) | Mô phỏng bench `demo` (TS5, TS6); Quartus `soc_40_demo` |
| CFG-DBG | như CFG-DEV, `NumCores = 1` | Không có | như trên | Gỡ lỗi bench (`test_dbg`, chỉ ghi log, không có phát biểu kiểm) | Chạy suite `dbg` |

Hai cấu hình CFG-DEV và CFG-DEMO khác nhau duy nhất ở file khởi tạo của ROM (`RomInit`); phần cứng còn lại giống hệt (số liệu Quartus của hai cấu hình trùng nhau, mục 13).

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_ibex` (`ibex_wrapper`) | Ibex RV32IMC `small` (vendor, D26) và hai cầu OBI → AXI | AXI master M0, M1; `irq_*` vào | `clk_i` / `rst_cpu_n` | Bộ nhớ lệnh/dữ liệu ở ngoài |
| `u_xbar` (`axi_xbar`) | Định tuyến 4 master × 5 slave theo `SlaveBase`/`SlaveMask`, phân xử round-robin, lỗi `DECERR` cho địa chỉ ngoài vùng | `xs_*` (master), `xm_*` (slave) | `clk_i` / `rst_sys_n` | ID slave rộng 6 bit |
| `u_rom` (`axi_mem`, `ReadOnly = 1`) | BootROM S0, nạp từ `RomInit` | AXI slave | `clk_i` / `rst_sys_n` | `RomWords` word |
| `u_sram` (`axi_mem`, `ReadOnly = 0`) | SRAM S1 | AXI slave | `clk_i` / `rst_sys_n` | `SramWords` word |
| `u_sdram_null` (`axi_null_slave`) | S2: chỗ giữ SDRAM, trả `SLVERR` | AXI slave | `clk_i` / `rst_sys_n` | Trạng thái giao dịch nhỏ |
| `u_apb` (`apb_interconnect_wrapper`) | S3: cầu AXI → APB, giải mã slot 4 KB, slot trống trả `pslverr` | AXI slave; `apb_req[8:0]`, `apb_rsp[8:0]` | `clk_i` / `rst_sys_n` | – |
| `u_dma` (`dma`) | Master M2 (đọc) và thanh ghi ở S4; đẩy AXIS vào cụm | AXI master, AXI slave, AXIS, `irq_o` | `clk_i` / `rst_sys_n` | Thanh ghi DMA |
| `u_uart`, `u_gpio`, `u_timer` | Ngoại vi APB slot 0, 1, 2 | APB, chân, `irq_o`; TIMER thêm `wdt_rst_o`, `irq_timer_o` | `clk_i` / `rst_sys_n` | Theo từng IP |
| `u_sysctrl` | Slot 6: tạo `rst_sys_no`, `rst_cpu_no`, ghi `RESET_CAUSE`, đọc `boot_sel` | APB; `rst_por_ni`, `pll_locked_i`, `boot_sel_i`, `wdt_rst_i` | `clk_i` / `rst_por_ni` | `RESET_CAUSE`, `SCRATCH` |
| `u_cluster` (`sha256_cluster`) | Slot 7: băm SHA-256/HMAC | APB, AXIS vào, `irq_o` | `clk_i` / `rst_sys_n` | Keyring, FIFO |
| `u_intmap` | Slot 8: gom ngắt mức thành `irq_fast`, ngắt phần mềm | APB, `irq_i[14:0]` | `clk_i` / `rst_sys_n` | `ENABLE`, `SW_IRQ` |

## Block diagram

Hình dưới là mạng AXI4 của `top_fpga`: bốn master vào `axi_xbar`, năm slave ra.

![top_fpga, mạng AXI4 — vẽ cho đồ án từ rtl/top_fpga/top_fpga.sv (nguồn docs/ip/top_fpga/top_fpga_bus.dgm.yml)](top_fpga_bus.svg){width=86%}

Vùng APB (S3) chia thành chín slot; ba slot chưa có IP trả lỗi thay vì treo bus:

![top_fpga, mạng APB — vẽ cho đồ án từ rtl/top_fpga/top_fpga.sv (nguồn docs/ip/top_fpga/top_fpga_apb.dgm.yml)](top_fpga_apb.svg){width=99%}

Ngắt và reset đi ngoài mạng bus:

![top_fpga, ngắt và reset — vẽ cho đồ án từ rtl/top_fpga/top_fpga.sv (nguồn docs/ip/top_fpga/top_fpga_irq_rst.dgm.yml)](top_fpga_irq_rst.svg){width=100%}

### Bản đồ địa chỉ

| Slave | Địa chỉ bắt đầu | Kích thước | Khối | Ghi chú |
|---|---|---|---|---|
| S0 | `0x0000_0000` | `RomWords × 4` (16 KB mặc định) | BootROM `u_rom` | Chỉ đọc; ghi trả `SLVERR` |
| S1 | `0x1000_0000` | `SramWords × 4` (64 KB mặc định) | SRAM `u_sram` | Đọc/ghi |
| S2 | `0x8000_0000` | 128 MB | `axi_null_slave` | Chỗ giữ SDRAM, mọi truy cập `SLVERR` |
| S3 | `0x4000_0000` | 1 MB | `apb_interconnect_wrapper` | Chín slot 4 KB (bảng dưới) |
| S4 | `0x5001_0000` | 64 KB | Thanh ghi DMA | Qua `axi_apb_bridge` và `dma_reg_top` |

| Master | Nguồn | Ghi chú |
|---|---|---|
| M0 | Ibex, cổng lệnh | Chỉ đọc |
| M1 | Ibex, cổng dữ liệu | Đọc và ghi |
| M2 | DMA | Chỉ đọc; kênh ghi nối 0 |
| M3 | Cầu JTAG → AXI (`u_dtm` + `u_dmi_axi`) | Đọc và ghi một beat; `AxLOCK`, `AxCACHE` nối 0 (BLK-DMIAXI-001) |

| Slot APB | Offset | Địa chỉ | Ngoại vi | Nguồn ngắt `intmap` | SPEC |
|---|---|---|---|---|---|
| 0 | `0x0000` | `0x4000_0000` | UART | 0 | BLK-UART-001 |
| 1 | `0x1000` | `0x4000_1000` | GPIO | 1 | BLK-GPIO-001 |
| 2 | `0x2000` | `0x4000_2000` | TIMER | 2 | BLK-TIMER-001 |
| 3, 4, 5 | `0x3000`…`0x5FFF` | `0x4000_3000`…`0x4000_5FFF` | SPI0, SD, VGA: chưa có IP | – | – |
| 6 | `0x6000` | `0x4000_6000` | SYSCTRL | – | BLK-SYSCTRL-001 |
| 7 | `0x7000` | `0x4000_7000` | `sha256_cluster` | 5 | BLK-SHA256CL-001 |
| 8 | `0x8000` | `0x4000_8000` | INTMAP | – | BLK-INTMAP-001 |

Nguồn ngắt `intmap` (bit của `irq_src`): 0 UART · 1 GPIO · 2 TIMER · 5 cụm SHA-256 · 6 DMA; bit 3, 4, 7…14 nối 0. Chi tiết ngắt của DMA: BLK-DMA-001.

## Giao dịch và luồng dữ liệu

1. **Lấy lệnh:** Ibex phát yêu cầu OBI ở cổng lệnh, cầu OBI → AXI (`u_instr_bridge`) đổi thành đọc AXI trên M0; `axi_xbar` giải mã địa chỉ `0x0000_0xxx` sang S0 và trả dữ liệu.
2. **Truy cập ngoại vi:** Ibex ghi/đọc `0x4000_xxxx` trên M1; `axi_xbar` chuyển tới S3; `apb_interconnect_wrapper` đổi sang APB tới đúng slot theo địa chỉ bit 15:12.
3. **Băm bằng DMA:** firmware ghi thanh ghi DMA ở `0x5001_0000` (đi S4), `START`; DMA đọc SRAM bằng burst INCR tối đa 16 beat trên M2 và đẩy AXIS vào `sha256_cluster`; cụm báo xong bằng ngắt nguồn 5 hoặc firmware thăm dò; DMA báo xong bằng nguồn 6.
4. **Ngắt:** nguồn ngắt mức → `intmap` (`RAW & ENABLE`) → `irq_fast_i` của Ibex; firmware xóa cờ tại IP nguồn.
5. **Reset:** `rst_por_ni` (từ `chip_de0nano`) vào SYSCTRL; SYSCTRL giữ `rst_sys_no` thấp tối thiểu `ResetCycles + 2` clock rồi nhả đồng bộ; `rst_cpu_no = rst_sys_no & ~CPU_CTRL.hold`.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Mọi slave AXI nhận cùng độ rộng ID `SlvIdWidth = 6` | Elaborate (Verilator `-Wall` sạch); mô phỏng |
| INV-002 | Slot APB `i` chỉ đáp khi địa chỉ [15:12] = `i` và [19:16] = 0; slot không có IP không bao giờ giữ `pready` thấp | Rà soát `apb_interconnect_wrapper`; slot 3…5 chưa có test (TBD-005) |
| INV-003 | M3 có tối đa một giao dịch đang bay và im lặng khi `rst_sys_n = 0` | BLK-DMIAXI-001 (INV-001, INV-002) |
| INV-004 | Giữ Ibex ở reset không làm reset phần còn lại của SoC (`rst_cpu_no` chỉ thêm điều kiện `hold`) | Rà soát RTL SYSCTRL; chưa test ở mức SoC |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-CLK | Clock `clk_i` (manifest: 50 MHz danh định; cấu hình đã đo 40 MHz) | Đầu vào | Vào | CLK-SYS | Bắt buộc | Mọi |
| IF-RST | Reset nguồn `rst_por_ni`, `pll_locked_i` | Đầu vào | Vào | CLK-SYS | Bắt buộc | Mọi |
| IF-BOOT | `boot_sel_i` | Đầu vào | Vào | CLK-SYS (qua 2 FF trong SYSCTRL) | Bắt buộc | Mọi |
| IF-UART | UART0 `uart_rx_i`, `uart_tx_o` | Ngoại vi | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-GPIO | GPIO 32 vào / 32 ra | Ngoại vi | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-JTAG | Giao diện quét di động `jtag_*` tới `sysdbg_dtm` (D59) | Bộ quét ngoài | Vào/ra | `jtag_tck_i` (CDC trong `sysdbg_dtm`) | Bắt buộc | Mọi |
| IF-STATUS | `core_sleep_o`, `rst_sys_no_o` | Trạng thái | Ra | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest `rtl/top_fpga/top_fpga.yml` và `rtl/top_fpga/top_fpga.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống `clk_sys` | CLK-SYS | Clock | – | Cạnh lên | Mọi |
| `rst_por_ni` | vào | 1 | Reset nguồn, mức thấp; `chip_de0nano` bảo đảm nhả đồng bộ với `clk_i` | CLK-SYS | Reset | – | Bất đồng bộ đặt, đồng bộ nhả | Mọi |
| `pll_locked_i` | vào | 1 | PLL đã khóa; đi vào SYSCTRL | CLK-SYS | Trạng thái | – | Lấy mẫu bởi SYSCTRL | Mọi |
| `boot_sel_i` | vào | 1 | 1 = ở lại bộ nạp UART; 0 = chạy ứng dụng nhúng nếu hợp lệ | CLK-SYS | Trạng thái | – | Qua 2 FF trong SYSCTRL | Mọi |
| `uart_rx_i` | vào | 1 | UART0 nhận | CLK-SYS | Dữ liệu | 1 (nghỉ) | Đồng bộ trong UART | Mọi |
| `uart_tx_o` | ra | 1 | UART0 phát | CLK-SYS | Dữ liệu | 1 (nghỉ) | Từ thanh ghi | Mọi |
| `gpio_in_i` | vào | 32 | Chân GPIO vào | CLK-SYS | Dữ liệu | – | Bộ lọc/đồng bộ trong `gpio` | Mọi |
| `gpio_out_o` | ra | 32 | Chân GPIO ra | CLK-SYS | Dữ liệu | 0 | Từ thanh ghi | Mọi |
| `jtag_tck_i`, `jtag_rst_ni` | vào | 1, 1 | TCK và reset miền quét (từ bộ quét của board) | TCK | Clock/Reset | – | – | Mọi |
| `jtag_ir_i`, `jtag_capture_i`, `jtag_shift_i`, `jtag_update_i`, `jtag_tdi_i` | vào | 5, 1, 1, 1, 1 | IR đã giải mã và trạng thái TAP (giao diện quét di động của `sysdbg_dtm`) | TCK | Điều khiển | 0 | Cạnh lên TCK | Mọi |
| `jtag_tdo_o` | ra | 1 | Dữ liệu quét ra | TCK | Dữ liệu | – | – | Mọi |
| `core_sleep_o` | ra | 1 | Ibex đang ngủ (WFI) | CLK-SYS | Trạng thái | – | Từ Ibex | Mọi |
| `rst_sys_no_o` | ra | 1 | Bản sao `rst_sys_no` của SYSCTRL (tích cực thấp) | CLK-SYS | Reset | 0 trong reset | Từ SYSCTRL | Mọi |

## Hành vi giao thức

- Bên trong top, AXI giữa master và slave do `axi_xbar` xử lý; top không thêm logic trên kênh AXI ngoài việc nối dây, nối 0 cho kênh ghi của M2, và cố định `AxLOCK`, `AxCACHE` của Ibex bằng 0.
- Slot APB trống trả `pready = 1`, `pslverr = 1`, `prdata = 0`.
- Cổng DMA AXIS (`msg_*`) nối trực tiếp tới cụm SHA-256; không có buffer thêm.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` của UART, GPIO, TIMER, cụm SHA-256, DMA (nguồn 0, 1, 2, 5, 6) | Mức cao | Theo từng IP | Firmware xóa cờ tại IP nguồn | Mặt nạ của IP, `ENABLE` của `intmap`, `mie` của Ibex | Không (một clock) | 0 |
| `irq_timer_o` của TIMER → `irq_timer_i` | Mức cao | `COUNT64 ≥ CMP64` (TIMER 64 bit, D91) | Firmware đổi `CMP64` hoặc tắt | `mie.MTIE` | Không | 0 |
| `irq_software_o` của `intmap` → `irq_software_i` | Mức cao | Ghi bit `SW_IRQ` | Ghi xóa bit | `mie.MSIE` | Không | 0 |
| `core_sleep_o` | Mức cao | Ibex ở WFI | Ibex dậy | – | Không | – |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| `rst_por_ni` | Bên tích hợp (`chip_de0nano`) **PHẢI** nhả `rst_por_ni` đồng bộ với `clk_i` | Đã chốt (D70); thực hiện ở BLK-CHIPDE0NANO-001 |
| Firmware và clock | Ảnh ROM/SRAM **PHẢI** được dựng với `SYS_CLK_HZ` đúng bằng tần số `clk_i` của bitstream (NCO của UART tính lúc dịch). Ảnh dựng mặc định ở 50 MHz nạp vào bitstream 40 MHz làm baud UART lệch 20% | Đã chốt (`fpga/de0-nano/synth_soc/run.sh` dựng đúng cho từng cấu hình); mô phỏng dùng ảnh khác (ASM-004) |
| Watchdog | `wdt_rst_o` của TIMER là mức giữ tới khi bị reset; SYSCTRL **PHẢI** reset cả TIMER trong reset do watchdog gây ra | Đã chốt (ASM-003 của BLK-SYSCTRL-001); chưa test ở mức SoC |
| `ndmreset_i`, `debug_req_i` | Nối 0 vì chưa có cầu JTAG → AXI và Ibex không có debug mode (D80) | Đã chốt; mở lại khi có `sysdbg` (TBD-004) |
| Master M3 | Cầu JTAG → AXI nối cổng quét `jtag_*` (D59: không gắn TAP cụ thể; `chip_de0nano` dùng `sld_virtual_jtag`) | Đã chốt (D109) |
| Slave S2 | Khi có SDRAM controller, thay `u_sdram_null`; bản đồ địa chỉ không đổi | TBD-004 |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | Danh định 50 MHz (D27); đã đo ở 40 MHz (Fmax 43,87 MHz, Slow 85C) | PLL của `chip_de0nano` (50 MHz × 4 / 5) | Miền duy nhất của lõi | Không gating ở mức top (Ibex vendor có module `prim_clock_gating` nội bộ; `soc_40_demo_hier.txt` ghi 2 LE) |

Fmax của Ibex đứng riêng là 45,2 MHz (D100), thấp hơn 50 MHz của D27; vì vậy `chip_de0nano` hạ clock hệ thống xuống 40 MHz. Quyết định hạ chính thức chưa ghi thành mục riêng (TBD-003).

## Tín hiệu đi qua miền clock (CDC)

Không áp dụng: một miền clock trong lõi. Đầu vào bất đồng bộ (`boot_sel_i`, `uart_rx_i`, `gpio_in_i`) được đồng bộ bên trong SYSCTRL, UART và GPIO.

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-POR | `rst_por_ni` | Tích cực mức thấp | Bất đồng bộ đặt, nhả đồng bộ (do `chip_de0nano`) | Chỉ SYSCTRL | Đồng bộ với CLK-SYS | `RESET_CAUSE` giữ qua reset hệ thống |
| RST-SYS | `rst_sys_n` (từ `rst_sys_no` của SYSCTRL) | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả | Mọi khối trừ SYSCTRL | Sau `ResetCycles + 2` clock | Theo từng IP |
| RST-CPU | `rst_cpu_n` (từ `rst_cpu_no`) | Tích cực mức thấp | `rst_sys_no` AND `~hold` | Ibex (`u_ibex`) | Khi `rst_sys_no` nhả và `hold = 0` | Ibex về `boot_addr` |

Trình tự: `rst_por_ni` nhả → SYSCTRL nhả `rst_sys_no` → Ibex chạy từ `0x0000_0080`. Reset do watchdog: `wdt_rst_o` → SYSCTRL → `rst_sys_no` (xem Hợp đồng tích hợp).

**Lưu ý mô phỏng Verilator:** Verilator chỉ reset các flip-flop reset bất đồng bộ khi thấy cạnh xuống của reset (trạng thái ban đầu của nó là ngẫu nhiên). Testbench `top_common.py` vì vậy đưa `rst_por_ni` lên 1 trước, chờ 3 chu kỳ, hạ 0 trong 20 chu kỳ rồi mới thả; bắt đầu ở 0 thì các flip-flop của Ibex giữ giá trị ngẫu nhiên.

## Power intent

Không áp dụng: một miền nguồn, không power gating, không clock gating mức top.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong `rtl/top_fpga/top_fpga.yml` (D24). Tên tham số `UpperCamelCase` (D22).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `RomWords` | Số word BootROM | 4096 (16 KB) | Lũy thừa 2 | word 32 bit | – | Mặt nạ S0; 16 M9K ở 4096 word; vi phạm gây `$error` |
| `RomInit` | File hex khởi tạo BootROM | `""` | Đường dẫn hợp lệ hoặc rỗng | – | `util/romgen.py`, `fw/` | Nội dung ROM; rỗng thì Quartus loại ROM (D104) |
| `SramWords` | Số word SRAM | 16384 (64 KB) | Lũy thừa 2 | word 32 bit | – | Mặt nạ S1; 64 M9K ở 16384 word |
| `NumCores` | Số lõi SHA-256 của cụm | 4 | ≥ 1 (đã tổng hợp và mô phỏng với 4, mô phỏng thêm 1) | – | – | LE, M9K, thông lượng băm |
| `InFifoDepth` | Độ sâu FIFO vào mỗi lane của cụm | 1024 | Theo `sha256_cluster` | word | – | M9K mỗi lane (4 M9K ở 1024) |
| `SocTarget` | Giá trị `SYSCTRL.TARGET` | 0 (FPGA) | 0 | – | – | Chỉ giá trị thanh ghi |

Tham số cục bộ cố định trong RTL: `NumMasters = 4`, `NumSlaves = 5`, `IdWidth = 4`, `SlvIdWidth = 6`, `NumApbSlots = 9`, `MaxOutstanding = 4`, `DmaMaxBurst = 16`.

# Biểu diễn dữ liệu và số học

Không áp dụng ở mức top: `top_fpga` không biến đổi dữ liệu, chỉ nối dây. Quy ước đáng chú ý: bộ nhớ little-endian; DMA đảo byte mỗi word khi đẩy AXIS (byte đầu ở `tdata[31:24]`, BLK-DMA-001); kích thước vùng nhớ tính bằng byte là `4 × Words`.

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

`top_fpga` không có FSM riêng. Hai thành phần riêng của top có trạng thái nhỏ:

- **`axi_null_slave`:** ghi: `WIdle → WData → WResp → WIdle` (nhận AW, nuốt W tới `wlast`, trả B `SLVERR`); đọc: nhận AR rồi trả `arlen + 1` beat R dữ liệu 0, `SLVERR`, `rlast` ở beat cuối. Một giao dịch mỗi hướng tại một thời điểm.
- **`apb_interconnect_wrapper`:** cầu `axi_apb_bridge` và bộ giải mã tổ hợp theo địa chỉ bit 19:12.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Cấp nguồn, `rst_por_ni` nhả | SYSCTRL nhả reset hệ thống; Ibex lấy lệnh từ ROM | Bootloader in banner `svp-boot 1` ra UART | Theo TEST-TS1 |
| OP-002 | `boot_sel_i = 1`, bộ nạp chờ | PC gửi ảnh qua UART theo giao thức nạp; ảnh vào SRAM rồi nhảy tới `entry` | Ảnh chạy trên Ibex | TEST-TS2 |
| OP-003 | `boot_sel_i = 0`, ROM có ứng dụng nhúng hợp lệ | Bootloader nhảy vào ứng dụng nhúng (selftest) | `SELFTEST PASS` ra UART | TEST-TS5 (khoảng 1,8 triệu chu kỳ) |
| OP-004 | Firmware cấu hình DMA và cụm | DMA đọc SRAM bằng M2, AXIS vào cụm, so digest | Digest, `len`, `frame_id`, `stream_id`, `mode` khớp `hashlib` | Trong selftest (TEST-TS5) |
| OP-005 | Ngắt từ nguồn | `intmap` → Ibex vào trình xử lý | Đúng `mcause`, xóa cờ nguồn | Trong selftest (TEST-TS5) |

## Hành vi theo cycle

Không áp dụng: waveform thuộc SPEC của từng IP (chưa có waveform WaveDrom cho `top_fpga`; TBD-007).

## Phân xử, đệm và thông lượng

- Phân xử bus: round-robin trong `axi_xbar` (D93), mỗi master một slave mỗi hướng tại một thời điểm; ba master hoạt động (M0, M1, M2).
- DMA đọc burst INCR tối đa 16 beat (`DmaMaxBurst = 16`); một burst outstanding. Thông lượng cụm ở mức IP: 3,806× so `NumCores = 1` (`results/sim/sha256_cluster/perf.csv`). **Thông lượng mức SoC chưa đo** (TBD-008).
- ID slave rộng 6 bit cho phép `axi_xbar` trả B/R về đúng master.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-ROM | ROM | 4096 × 32 | AXI slave (một cổng đọc) | 2 cycle AR → R đầu | Không (chỉ đọc) | `RomInit` (`.hex`) | Không | `axi_mem`, 16 M9K (`results/syn_fpga/soc_40_demo_hier.txt`) |
| MEM-SRAM | RAM | 16384 × 32 | AXI slave (đọc/ghi độc lập) | 2 cycle | Theo byte (`wstrb`) | Không khởi tạo; không bị reset xóa | Không | `axi_mem`, 64 M9K |
| MEM-OTH | FIFO trong IP | – | – | – | – | – | – | UART 2 M9K, cụm SHA-256 29 M9K (xem mục 13) |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: `top_fpga` không có thanh ghi riêng. Thanh ghi của từng IP nằm ở `rtl/<ip>/<ip>_regs.yml` (D25), header C `sw/include/<ip>_regs.h` (sinh). Địa chỉ cơ sở của IP ở bảng bản đồ (mục 5.2) và hiện trùng với `fw/common/soc_map.h` viết tay (TBD-002 của BLK-SOC-001).

## Trình tự lập trình

Do firmware thực hiện (BLK-BOOT-001): đọc `SYSCTRL.RESET_CAUSE`, in banner, chọn nguồn khởi động theo `BOOT_MODE.boot_sel`, nạp ảnh qua UART hoặc chạy ứng dụng nhúng; ứng dụng bật `intmap.ENABLE` và `mie` tương ứng. Selftest (`fw/apps/selftest`, D103) làm mẫu: kiểm SRAM, TIMER, cụm SHA-256, DMA ba độ dài, ngắt, GPIO.

## Kết nối thanh ghi với thiết kế

| Trường / tín hiệu | Điều khiển / quan sát |
|---|---|
| `SYSCTRL.CPU_CTRL.hold` | `rst_cpu_n` (giữ Ibex ở reset) |
| `SYSCTRL.BOOT_MODE.boot_sel` | `boot_sel_i` đã qua 2 FF |
| `INTMAP.SW_IRQ`, `ENABLE`, `RAW` | `irq_software_i`, `irq_fast_i[14:0]` của Ibex |
| `TIMER` (chế độ 64 bit) | `irq_timer_i` và `wdt_rst_o` → `wdt_rst_i` của SYSCTRL |
| `DMA` `SRC_ADDR`, `LEN`, `TUSER_*`, `CTRL.START` | Giao dịch đọc trên M2 và AXIS tới cụm |

## Hành vi truy cập bus

Truy cập tới slot APB không có IP, hoặc địa chỉ ngoài 64 KB đầu của vùng 1 MB, trả `SLVERR` (qua `pslverr`). Truy cập tới S2 trả `SLVERR`. Truy cập tới địa chỉ không thuộc slave nào do `axi_xbar` trả `DECERR`. Ghi vào BootROM trả `SLVERR`. UART có cửa sổ địa chỉ lặp lại ngoài cửa sổ, không báo `PSLVERR` (D62).

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Truy cập S2 (SDRAM chưa có) | `SLVERR`, dữ liệu đọc 0, bus không treo | Không | Không cần | – |
| ERR-002 | Truy cập slot APB 3, 4, 5 hoặc địa chỉ trong vùng APB nhưng ngoài 64 KB | `pslverr` → `SLVERR` | Không | Không cần | – |
| ERR-003 | Địa chỉ ngoài mọi slave | `DECERR` từ `axi_xbar` | Không | Không cần | – |
| ERR-004 | Ghi vào BootROM | `SLVERR`, ROM không đổi | Không | Không cần | – |
| ERR-005 | Ảnh nạp qua UART sai CRC/header | Bootloader NAK hoặc CAN, ở lại bộ nạp | Không | Gửi lại | – (BLK-BOOT-001; TEST-TS3, TS4) |
| ERR-006 | `RomWords` hoặc `SramWords` không phải lũy thừa 2 | `$error` lúc elaborate | – | Sửa tham số | – |

ERR-001 đến ERR-004 là hành vi theo thiết kế và theo SPEC của IP tương ứng; chúng **chưa được kiểm ở mức SoC** (TBD-005).

# Hiệu năng, công suất và diện tích

Nguồn: `results/syn_fpga/soc_summary.csv` (ba dòng `soc_40_dev`, `soc_40_demo`; commit ghi trong file là `96d02b4-dirty`; Quartus Prime Lite `24.1std.0 Build 1077`; lệnh `fpga/de0-nano/synth_soc/run.sh`; EP4CE115F29C7 (board cũ, trước D107), top `chip_de0nano`, `ClkMult = 4`, `ClkDiv = 5`) và `results/syn_fpga/soc_40_demo_hier.txt`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Logic element | Vừa EP4CE22F17C6 (22 320 LE) | `soc_40_dev`, `soc_40_demo`, `NumCores = 4` | Quartus fitter | **Chưa đo trên EP4CE22.** Số đo cũ trên EP4CE115 (`NumCores = 4`, SRAM 64 KB, trước D107): 39 670 LE (34,65%) cả hai cấu hình | Mục tiêu |
| PPA-001b | Thanh ghi | – | như trên | Quartus | 19 339 FF | – |
| PPA-001c | Khối nhớ | 66 M9K của EP4CE22F17C6 | như trên | Quartus | Chưa đo trên EP4CE22. Số đo cũ trên EP4CE115: 111 M9K (25,7% của EP4CE115): ROM 16, SRAM 64, cụm SHA-256 29, UART 2; 810 240 bit nhớ | Mục tiêu |
| PPA-001d | Bộ nhân | – | như trên | Quartus | 2 phần tử 9×9 (một bộ nhân 18×18 của Ibex) | – |
| PPA-002 | Fmax `clk_sys` | Lớn hơn tần số cấu hình | 40 MHz, mô hình Slow 1200mV 85C | Quartus STA | **43,87 MHz**, slack setup **+2,206 ns** ở 40 MHz | Cứng |
| PPA-003 | Fmax so mục tiêu D27 (50 MHz) | ≥ 50 MHz | – | – | **Chưa đạt**: Fmax Ibex độc lập 45,2 MHz (`results/syn_fpga/ip_summary.csv`, dòng `ibex_wrapper`, commit `31d00a6`); cấu hình 50 MHz (`soc_50_dev`) có trong `run.sh` nhưng chưa chạy | Cứng (D27), chưa đạt |
| PPA-004 | Thông lượng hash mức SoC | – | – | – | **Chưa đo** (TBD-008) | Mục tiêu |
| PPA-005 | Công suất | – | – | – | **Chưa đo** (TBD-009) | – |

Phân rã theo khối từ `soc_40_demo_hier.txt` (LE, FF trong ngoặc; số của chính khối, gồm con):

| Khối | LE | FF | M9K |
|---|---|---|---|
| `top_fpga:u_top` (tổng, không kể PLL) | 39 666 | 19 337 | 111 |
| `sha256_cluster:u_cluster` | 26 422 | 14 887 | 29 |
| `ibex_wrapper:u_ibex` (2 phần tử nhân 9 bit) | 5 778 | 2 004 | 0 |
| `axi_xbar:u_xbar` | 2 579 | 306 | 0 |
| `gpio:u_gpio` | 1 844 | 837 | 0 |
| `timer:u_timer` | 917 | 382 | 0 |
| `apb_interconnect_wrapper:u_apb` | 811 | 116 | 0 |
| `dma:u_dma` | 644 | 384 | 0 |
| `axi_mem:u_sram` | 253 | 85 | 64 |
| `uart:u_uart` | 245 | 129 | 2 |
| `axi_mem:u_rom` | 227 | 84 | 16 |
| `sysctrl:u_sysctrl` | 116 | 88 | 0 |
| `intmap:u_intmap` | 36 | 16 | 0 |
| `axi_null_slave:u_sdram_null` | 31 | 19 | 0 |

Ghi chú: GPIO chiếm 1 844 LE vì bộ lọc `gpio_filter` (1 382 LE); số lớn bất thường so với các ngoại vi khác, chưa phân tích (TBD-010). Timing chỉ có ở một góc (Slow 1200mV 85C); chưa đọc góc Fast và 0C.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). Lint sạch: Verilator `-Wall`, Verible lint, Verible format (Icarus elaborate bỏ qua vì có mã vendor). `top_fpga.sv` dùng Emacs verilog-mode AUTO (`AUTOINST`, `AUTO_TEMPLATE`); sau mỗi lần đổi cổng chạy `util/vauto.sh`; không sửa tay vùng automatic.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `top_fpga` | Ghép SoC | `chip_de0nano` / `u_top` | CLK-SYS | Cổng mục 6.2 |
| `ibex_wrapper` | Ibex + hai cầu OBI → AXI | `top_fpga` / `u_ibex` | CLK-SYS / RST-CPU | AXI master M0, M1 |
| `axi_xbar` | Crossbar AXI4 | `top_fpga` / `u_xbar` | CLK-SYS / RST-SYS | AXI |
| `axi_mem` (×2) | BootROM, SRAM | `top_fpga` / `u_rom`, `u_sram` | CLK-SYS / RST-SYS | AXI slave |
| `axi_null_slave` | S2 chỗ giữ | `top_fpga` / `u_sdram_null` | CLK-SYS / RST-SYS | AXI slave |
| `apb_interconnect_wrapper` | Cầu AXI → APB, bộ giải mã | `top_fpga` / `u_apb` | CLK-SYS / RST-SYS | AXI slave, APB |
| `dma` | DMA MEM2STREAM | `top_fpga` / `u_dma` | CLK-SYS / RST-SYS | AXI master M2, AXI slave S4, AXIS |
| `uart`, `gpio`, `timer`, `sysctrl`, `intmap`, `sha256_cluster` | Ngoại vi APB, cụm | `top_fpga` / `u_*` | CLK-SYS / RST-SYS (SYSCTRL: RST-POR) | APB |

Khai báo `depends` của manifest: `apb_pkg`, `axi_xbar`, `axi_apb_bridge`, `axi_mem`, `ibex_wrapper`, `dma`, `uart`, `gpio`, `timer`, `sysctrl`, `sha256_cluster`, `intmap`.

## Giả định tổng hợp

Một clock, reset bất đồng bộ nhả đồng bộ, không latch, không tri-state, không primitive riêng của vendor trong lõi (chỉ suy ra bộ nhớ). **Cấu hình Ibex `small`; thư mục vendor bỏ `prim_fifo_sync.sv` (trùng tên module khác cổng với `prim_fifo_sync` của đồ án) và `ibex_trvk.sv` (CHERIoT, nhánh generate tắt), D101**; bỏ thêm `prim_sync_reqack.sv`, `prim_cdc_rand_delay.sv` và vá khởi tạo không hằng của `unused_scramble_inputs` khi chạy Quartus (D100). Mã vendor giữ nguyên.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Chỉ Verilator (Ibex vendor không chạy trên Icarus). Bench cocotb chạy firmware thật: ROM được nạp từ `rom_dev.hex` (chỉ bootloader) hoặc `rom_demo.hex` (bootloader và selftest nhúng) dựng bằng `make -C fw OUT=… BAUD=1562500` (NCO = 32768: mỗi bit UART đúng 32 chu kỳ clk, nhanh hơn 13,5 lần so với 115 200 baud mà đường dữ liệu giống hệt). Testbench giả lập bộ thu/phát UART 8N1 và giao thức nạp BLK-BOOT-001 (`sw/pc_app/boot_proto.py`, `boot_tool.py`). Test chia nhóm TS1…TS6 (CLAUDE.md quy tắc 12), khai báo trong `dv/top_fpga/top_fpga_tests.yml`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-TS1 (`test_ts1_banner`) | REQ-RST-001, REQ-BUS-001, REQ-APB-001, REQ-IO-001 | `boot_sel = 1`; reset rồi chờ | Banner `svp-boot 1`, rồi ký tự `C` (sẵn sàng) trên UART | Có định hướng | CFG-DEV (bench `dev`, n4) |
| TEST-TS2 (`test_ts2_load_selftest`) | REQ-MAP-001, REQ-BUS-001, REQ-IO-001 | Nạp `selftest.elf` qua UART vào SRAM, chạy trên Ibex | `SELFTEST PASS`, không có `FAIL` | Có định hướng | CFG-DEV |
| TEST-TS3 (`test_ts3_block_nak_retry`) | REQ-IO-001 | Như TS2 nhưng khối 1 hỏng CRC ở lần gửi đầu | Bộ nạp NAK rồi nhận lại; `SELFTEST PASS` | Có định hướng | CFG-DEV |
| TEST-TS4 (`test_ts4_bad_magic`) | REQ-IO-001, ERR-005 | Header sai byte magic | `CAN` rồi mã lỗi `ERR_MAGIC` hoặc `ERR_HDR_CRC` | Có định hướng | CFG-DEV |
| TEST-TS5 (`test_ts5_embedded_app`) | REQ-BOOT-001, REQ-IRQ-001, REQ-BUS-001, REQ-IO-001, REQ-MAP-001, REQ-APB-001 | `boot_sel = 0`, ROM có ứng dụng nhúng; chờ dòng kết luận `SELFTEST ` (tối đa 4 triệu chu kỳ) | Dòng kết luận bắt đầu bằng `PASS`. Selftest kiểm SRAM, TIMER, cụm SHA-256, DMA ba độ dài (3, 301, 1001 byte) và một lần chờ bằng ngắt, ngắt phần mềm, ngắt timer 64 bit, nguồn intmap 2 và 6, GPIO ghi và đọc lại (D103) | Có định hướng (tích hợp) | CFG-DEMO (bench `demo`, n4) |
| TEST-TS6 (`test_ts6_sw17_stays_in_loader`) | REQ-BOOT-001 | `boot_sel = 1` với ROM có ứng dụng nhúng | Ở lại bộ nạp (`C`), không có dòng `SELFTEST` | Có định hướng | CFG-DEMO |

Bench `dbg` (`test_dbg`, suite `dbg`, `NumCores = 1`) chỉ ghi log lấy lệnh và các CSR của Ibex để gỡ lỗi, không có phát biểu kiểm và không nằm trong `regress`/`full`.

## Mô hình tham chiếu và vector chính thức

Mô hình: testbench so chuỗi UART đầu ra; selftest tự so digest SHA-256 với `hashlib` (D103) và báo `SELFTEST PASS`/`FAIL`. Giao thức nạp UART kiểm bằng cùng thư viện `sw/pc_app/boot_tool.py` mà người dùng sẽ dùng với board. Vector chính thức của SHA-256 nằm ở mức IP (NIST CAVP, RFC 4231).

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA, formal hay coverage cho `top_fpga` (TBD-011); chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/top_fpga/top_fpga_mutants.yml`; chạy `make mutate IP=top_fpga` (chỉ Verilator). Mutant gắn với bench: bench `dev` dùng TS1, TS4; bench `demo` dùng TS5, TS6 (cấu hình n4). Mỗi mutant bị bắt khi ít nhất một test của bench FAIL; `summary.csv` ghi số mutant bị bắt theo lô, không ghi test cụ thể đã bắt từng mutant.

| Mã | Lỗi cài vào | Bench (test dùng để bắt) |
|---|---|---|
| MUT-S1 | Vùng APB đặt sai chỗ (`0x4100_0000`) | `dev` (TS1, TS4) |
| MUT-S2 | SRAM đặt sai chỗ (`0x1100_0000`): ngăn xếp bootloader mất | `dev` |
| MUT-S3 | `uart_rx` không nối (luôn 1) | `dev` |
| MUT-S4 | `boot_sel_i` không nối (luôn 0) | `demo` (TS5, TS6) |
| MUT-S5 | Cụm SHA-256 nối nhầm slot APB 6 (trùng SYSCTRL) | `demo` |
| MUT-S6 | TIMER nối nhầm slot APB 3 | `demo` |
| MUT-S7 | Ngắt DMA và SHA đổi chỗ trong `intmap` | `demo` |
| MUT-S8 | Ngắt TIMER không vào `intmap` | `demo` |
| MUT-S9 | Thanh ghi DMA đặt sai chỗ (`0x5002_0000`) | `demo` |
| MUT-S10 | DMA đọc luôn burst 1 beat (`arlen = 0`) | **Mutant tương đương ở mức SoC**: chỉ chậm hơn, digest vẫn đúng, test lọt. Đã gỡ khỏi `top_fpga_mutants.yml` kèm chú thích; độ dài burst của DMA được kiểm ở `dv/dma/dma_mutants.yml` (mutant D7, D8) |
| MUT-S11 | `irq_software` của Ibex không nối | `demo` |
| MUT-S12 | `irq_timer` của Ibex không nối | `demo` |

## Kết quả

Nguồn: `results/sim/top_fpga/summary.csv` (Verilator 5.054 2026-11-01 rev conda-forge build; commit ghi trong file là `96d02b4-dirty`, tức chạy trên cây làm việc chưa commit của phiên 08; ngày 2026-12-19). Ba dòng dùng ở đây: hai dòng `regress` cuối (bench `dev` lúc 09:34:24 và bench `demo` lúc 09:44:04) và hai dòng `mutation` cuối (10:56:34 và 10:57:23). Các dòng FAIL và mutation sớm hơn trong file là các lần chạy gỡ lỗi trong phiên 08 (sửa testbench, sửa `simflow`), không dùng làm kết quả.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL | Ghi chú |
|---|---|---|---|---|---|---|
| regress | `dev` | Verilator 5.054 | n4 (`NumCores = 4`, `rom_dev.hex`) | 4 (TS1, TS2, TS3, TS4) | 0 | 579,9 s |
| regress | `demo` | Verilator 5.054 | n4 (`rom_demo.hex`) | 2 (TS5, TS6) | 0 | 99,3 s |
| mutation | `dev`, `demo` | Verilator 5.054 | S1…S6 | 6/6 bị bắt | 0 lọt | lúc 10:56:34 |
| mutation | `demo` | Verilator 5.054 | S7…S12 | 5/6 bị bắt | 1 lọt (S10, tương đương) | lúc 10:57:23 |

Tổng: **6/6 test mức SoC PASS; mutation 11/11 mutant không tương đương bị bắt**, S10 là mutant tương đương (đã gỡ khỏi danh sách). Chưa có dòng log chạy lại mutation sau khi gỡ S10; kết luận 11/11 dựa trên hai dòng 10:56 và 10:57 cộng với nhật ký phiên 08 (`notes/sessions/2026-12-19_session08.md`).

Lint (`make lint IP=top_fpga`, chạy lại ngày 2026-12-19 trên commit `128e21f` khi soạn tài liệu này, không ghi vào `results/`): Verilator `-Wall` sạch (waiver `lint/top_fpga.vlt`), Icarus elaborate bỏ qua (có mã vendor), Verible lint sạch, Verible format sạch. Các waiver của `lint/top_fpga.vlt`, mỗi cái có lý do trong file: bỏ qua cảnh báo trong `vendor/` (D57, D84); bỏ qua cảnh báo trong `rtl/<ip>` đã lint sạch riêng; `PINCONNECTEMPTY` trong `top_fpga.sv` (đầu ra Ibex để hở có chủ đích, cấu hình small); `UNUSEDSIGNAL` trong `top_fpga.sv` (mảng bus khai báo đủ kênh, phần không dùng: M3, phản hồi của master chỉ-đọc, `AxSIZE`/`AxBURST`/`AxLOCK`/`AxCACHE`); `UNOPTFLAT` của hai file Ibex vendor (vòng tổ hợp giả theo bit).

**Những gì chưa kiểm chứng (xem TBD-005):** chưa nạp board thật; ROM mô phỏng dựng với `BAUD = 1 562 500` còn ROM của bitstream dựng với `SYS_CLK_HZ = 40 MHz` (hai ảnh khác nhau); ngắt UART và GPIO chưa có test mức SoC; `gpio_in` chưa kiểm; watchdog reset chưa kiểm ở mức SoC; truy cập S2, slot APB 3…5 và `DECERR` chưa có test; chưa có test riêng cho `axi_null_slave` và `apb_interconnect_wrapper`.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97); không có ở bản FPGA |
| Clock / reset khi test | `rst_por_ni` điều khiển trực tiếp; Verilator cần reset đưa lên 1 trước khi hạ (mục 7.3) |
| Quan sát khi chạy | UART (banner, kết quả selftest), GPIO, `core_sleep_o`, `rst_sys_no_o`; SignalTap chưa dùng |

# Tích hợp physical design và timing

## Ràng buộc timing

Nguồn: tạo tự động trong `fpga/de0-nano/synth_soc/run.sh` (file `<tên>.sdc` sinh ra, không giữ trong git).

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLOCK_50 | `CLOCK_50` (cổng của `chip_de0nano`) | Chính | 20 ns (50 MHz) | `derive_clock_uncertainty` | Một nhóm | `create_clock` trong `run.sh` |
| `clk_sys` | Ra của `altpll` | Sinh ra (`derive_pll_clocks`) | 25 ns (40 MHz) | như trên | Một nhóm | `derive_pll_clocks` trong `run.sh` |

## Ngân sách timing giao tiếp

Cổng của `top_fpga` được `chip_de0nano` nối thẳng tới chân board; `run.sh` khai báo `set_false_path` từ `KEY[*]`, `SW[*]`, `UART_RXD` và tới `LED[*]`, `UART_TXD`. Đường tới hạn của lõi: chưa phân tích (TBD-012); biết rằng Ibex độc lập đạt 45,2 MHz và SoC đạt 43,87 MHz.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| EXC-001 | `set_false_path` | `KEY[*]`, `SW[*]`, `UART_RXD` | – | Mọi | – | Mọi | Đầu vào bất đồng bộ của người dùng, được đồng bộ bên trong |
| EXC-002 | `set_false_path` | Mọi | – | `LED[*]`, `UART_TXD` | – | Mọi | Đầu ra không có ràng buộc timing với thiết bị bên ngoài |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | EP4CE22F17C6, Quartus Prime Lite 24.1; chân từ `fpga/de0-nano/DE0_Nano_pins.qsf`; SoC (số đo cũ trên EP4CE115, trước D107) chiếm 34,65% LE và 25,7% M9K |
| ASIC (SKY130, OpenLane2) | Hoãn (D97): `top_asic` chưa có; ROM/SRAM sẽ thay bằng macro hoặc flop |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Không có kiểm quyền mức bus; bất kỳ master nào đọc được mọi slave. Keyring bảo vệ khóa trong cụm SHA-256 (không có đường đọc ngược, BLK-SHA256CL-001) | Ở mức IP; mức SoC chưa có test (TEST-SOC-011 của BLK-SOC-001 chưa chạy) |
| Cổng debug | Không có cầu JTAG → AXI trong bản này; không có đường ngoài ngoài UART | Rà soát |
| Xóa bí mật | Không áp dụng ở mức top | – |
| Độ tin cậy | Slave trống trả lỗi thay vì treo; watchdog bark/bite cứu hệ thống treo | ERR-001…004; watchdog chưa test mức SoC |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-MAP-001 | `SlaveBase`, `SlaveMask`, `u_xbar` | TEST-TS1…TS5; MUT-S1, S2, S9 | Mô phỏng, mutation | CFG-DEV, CFG-DEMO | PASS; mutant S1, S2, S9 bị bắt (`results/sim/top_fpga/summary.csv`, commit `96d02b4-dirty`) |
| REQ-MAP-002 | `axi_null_slave` | Không có | – | – | **Chưa kiểm ở mức SoC** (TBD-005) |
| REQ-BUS-001 | Các gán `xs_*[2]`, `xs_*[3]`; `u_ibex`, `u_dma` | TEST-TS1…TS5 | Mô phỏng | CFG-DEV, CFG-DEMO | PASS (DMA đọc SRAM → cụm trong TS5) |
| REQ-BUS-002 | `IdWidth`, `SlvIdWidth` | Lint, TEST-TS1…TS5 | Lint, mô phỏng | Mọi | PASS (lint sạch 2026-12-19, mô phỏng PASS) |
| REQ-APB-001 | `u_apb`, `apb_rsp[3..5]` | TEST-TS1…TS5; MUT-S5, S6 | Mô phỏng, mutation | Mọi | PASS cho slot 0, 1, 2, 6, 7, 8 (mutant S5, S6 bị bắt); slot 3…5: chưa kiểm |
| REQ-IRQ-001 | `irq_src`, `u_intmap`, `irq_timer`, `irq_software` | TEST-TS5; MUT-S7, S8, S11, S12 | Mô phỏng, mutation | CFG-DEMO | PASS cho ngắt phần mềm, timer, nguồn 2, nguồn 6; mutant bị bắt; UART, GPIO chưa kiểm |
| REQ-RST-001 | `u_sysctrl`, `rst_sys_n`, `rst_cpu_n`, `wdt_rst` | TEST-TS1 | Mô phỏng | Mọi | PASS cho reset nguồn → banner; watchdog chưa kiểm |
| REQ-CLK-001 | `clk_i` | Rà soát; PPA-002 | Phân tích tĩnh | Mọi | Một clock; Fmax 43,87 MHz (`results/syn_fpga/soc_summary.csv`) |
| REQ-BOOT-001 | `boot_sel_i`, `boot_addr_i` | TEST-TS5, TS6; MUT-S4 | Mô phỏng, mutation | CFG-DEMO | PASS; mutant S4 bị bắt |
| REQ-IO-001 | `u_uart`, `u_gpio` | TEST-TS1…TS5; MUT-S3 | Mô phỏng, mutation | Mọi | PASS cho UART và `gpio_out`/`DATA_OUT_RB`; `gpio_in` chưa kiểm |
| REQ-CFG-001 | `g_bad_size` | Rà soát | Rà soát | Mọi | Chưa có test cấu hình sai (TBD-006) |
| REQ-PPA-001 | Toàn SoC | PPA-001 | Quartus | CFG-DEV, CFG-DEMO | 39 670 LE, 19 339 FF, 111 M9K, 2 MULT9 (`results/syn_fpga/soc_summary.csv`, commit `96d02b4-dirty`) |
| REQ-PPA-002 | Toàn SoC | PPA-002 | Quartus STA | `soc_40_*` | Đạt ở 40 MHz (43,87 MHz; slack +2,206 ns); chưa đạt 50 MHz của D27 |
| REQ-VER-001 | `dv/top_fpga/` | TEST-TS1…TS6 | Mô phỏng | Verilator n4 | 6/6 PASS (`results/sim/top_fpga/summary.csv`) |
| REQ-VER-002 | `dv/top_fpga/top_fpga_mutants.yml` | MUT-S1…S12 | Mutation | Verilator n4 | 11/11 mutant không tương đương bị bắt; S10 tương đương |
| REQ-VER-003 | `lint/top_fpga.vlt` | `make lint IP=top_fpga` | Lint | Mọi | Sạch (chạy 2026-12-19, commit `128e21f`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | `chip_de0nano` cấp `rst_por_ni` nhả đồng bộ và `pll_locked_i` đúng | Reset an toàn | Đã chốt (D70) |
| ASM-002 | Giả định | Firmware chỉ chạm các slot APB có IP; chạm slot trống nhận `SLVERR` | Không treo bus | Mở, chưa có test |
| ASM-003 | Giả định | Mọi master dùng INCR, size 4 byte, burst không vượt biên 4 KB | `axi_mem` không kiểm biên 4 KB | Đã chốt (BLK-AXIMEM-001) |
| ASM-004 | Giả định | Ảnh ROM mô phỏng (BAUD 1 562 500) và ảnh ROM của bitstream (40 MHz, 115 200 baud) chỉ khác hằng số UART, mã còn lại giống hệt | Kết quả mô phỏng đại diện cho bitstream | Mở: chưa chứng minh bằng so sánh mã máy |
| DEP-001 | Phụ thuộc | `axi_xbar`, `axi_mem`, `ibex_wrapper`, `dma`, `intmap`, `sysctrl` (có `rst_cpu_no`), `timer` (64 bit), `sha256_cluster`, `uart`, `gpio`, `axi_apb_bridge` | Mọi yêu cầu | Đã có, mỗi IP có SPEC riêng |
| DEP-002 | Phụ thuộc | Firmware `fw/` (bootloader, selftest), `sw/pc_app/boot_tool.py` | TEST-TS1…TS6 | Đã có |
| D59 | Quyết định | Một SoC cho FPGA và ASIC; lõi dùng chung | `top_fpga` tách khỏi `chip_de0nano` | Đã chốt |
| D78 | Quyết định | Hai mạng bus AXI và APB; cổng lệnh Ibex qua M0 | Kiến trúc | Đã chốt |
| D83, D95 | Quyết định | Tên và cấu trúc `apb_interconnect_wrapper`; thanh ghi DMA ở S4 | Mạng bus | Đã chốt |
| D86, D90, D91 | Quyết định | `intmap` gom ngắt; `irq_timer_i` từ TIMER 64 bit | Ngắt | Đã chốt |
| D87 | Quyết định | SYSCTRL có `rst_cpu_no` | Reset | Đã chốt, đã cài |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Phạm vi | Đã chốt |
| D100 | Quyết định | Đường tổng hợp Ibex cho Quartus; Ibex 45,2 MHz | Clock 40 MHz | Đã chốt |
| D101 | Quyết định | `top_fpga` + `chip_de0nano`; loại `prim_fifo_sync`, `ibex_trvk` vendor | Cấu trúc | Đã chốt |
| D102, D103 | Quyết định | Firmware khởi động; mở rộng selftest | TEST-TS2…TS6 | Đã chốt |
| D105 | Quyết định | Cây thư mục mới | Đường dẫn trong tài liệu | Đã chốt |
| TBD-001 | Chưa quyết | Đối chiếu từng điều khoản IHI 0022/0024 | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-002 | Chưa quyết | Sinh bản đồ địa chỉ, slot, nguồn ngắt từ `top_fpga.yml` (CLAUDE.md quy tắc 2); `soc_map.h` viết tay | Một nguồn duy nhất | Khi có generator |
| TBD-003 | Chưa quyết | Ghi quyết định chính thức hạ `clk_sys` từ 50 xuống 40 MHz (D27 vs D100) hoặc tối ưu đường găng Ibex; chạy `soc_50_dev` | Clock | Trước báo cáo |
| TBD-004 | Chưa có IP | SDRAM controller, MAC + UDP, VGA, SD, SPI0; slot 3…5 và S2 là chỗ giữ | Phạm vi | Giai đoạn 2 |
| TBD-005 | Chưa kiểm | Trên board mới chạy selftest (2026-12-22); ngắt UART và GPIO, `gpio_in`, watchdog reset, truy cập S2/slot 3…5/`DECERR` chưa có test mức SoC; ảnh ROM mô phỏng khác ảnh bitstream | Độ tin cậy | Sau lần nạp board đầu |
| TBD-006 | Chưa quyết | Test `elab_fail` cho `RomWords`, `SramWords` sai | REQ-CFG-001 | Nếu cần |
| TBD-007 | Chưa quyết | Waveform WaveDrom | Tài liệu | Sau khi có hạ tầng |
| TBD-008 | Chưa đo | Thông lượng hash mức SoC (DMA → cụm), tăng tốc so với phần mềm trên Ibex | PPA-004 | Sau lần nạp board đầu |
| TBD-009 | Chưa đo | Công suất | PPA-005 | Chưa lên kế hoạch |
| TBD-010 | Chưa quyết | Phân tích LE lớn của `gpio_filter` (1 382 LE) | Diện tích | Nếu cần giảm LE |
| TBD-011 | Chưa quyết | SVA và coverage mức SoC | Kiểm chứng | Nếu cần |
| TBD-012 | Chưa quyết | Đọc đường tới hạn trong báo cáo STA; timing chỉ ở góc Slow 85C | Timing | Khi tối ưu Fmax |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| `clk_sys` | Clock hệ thống của lõi (`clk_i` của `top_fpga`) |
| M0…M3, S0…S4 | Master và slave của `axi_xbar` theo bản đồ địa chỉ |
| Slot APB | Cửa sổ 4 KB trong vùng APB 1 MB; chỉ số = địa chỉ [15:12] |
| `intmap` | IP gom ngắt mức vào `irq_fast_i` của Ibex (D86) |
| `rst_sys_no`, `rst_cpu_no` | Reset hệ thống và reset CPU do SYSCTRL tạo |
| `SW[0]` (`boot_sel_i`) | 1 = ở lại bộ nạp UART; 0 = chạy ứng dụng nhúng nếu hợp lệ |
| M9K | Khối nhớ 9 Kbit của Cyclone IV E |
| `SLVERR`, `DECERR` | Mã phản hồi AXI: slave báo lỗi; không có slave ở địa chỉ |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D59, D78, D83, D86, D87, D90, D93–D95, D97, D100–D105 trong `notes/decisions.md`.
