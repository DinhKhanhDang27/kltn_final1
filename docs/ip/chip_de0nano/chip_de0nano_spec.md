---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "chip_de0nano"
subtitle: "Top theo board DE0-Nano: PLL clk_sys, đồng bộ reset nguồn, ánh xạ chân board vào top_fpga"
doc_id: "BLK-CHIPDE0NANO-001"
version: "0.3"
date: "2026-12-22"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "chip_de0nano"
ip_version: "0.3.0"
ip_status: "draft"
manifest: "rtl/chip_de0nano/chip_de0nano.yml"
landscape: true
revisions:
  - version: "0.3"
    date: "2026-12-22"
    author: "Phạm Chí Đạt"
    change: "D109, D110: thêm u_vjtag (sysdbg_vjtag_altera, sld_virtual_jtag) nối cổng quét jtag_* của top_fpga; SDC có altera_reserved_tck tách nhóm với clk_sys"
  - version: "0.2"
    date: "2026-12-21"
    author: "Phạm Chí Đạt"
    change: "D107: chuyển sang board DE0-Nano (EP4CE22F17C6): KEY[1:0], SW[3:0], LED[7:0], boot_sel = SW[0], UART ra header GPIO_0 (tùy chọn), NumCores = 1, SRAM 16 KB; số liệu Quartus cũ ghi rõ là đo trên EP4CE115 trước D107"
  - version: "0.1"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho chip_de0nano (ghép SoC, D101): PLL 50 → 40 MHz, đồng bộ reset, ánh xạ SW/KEY/LED/UART, kết quả Quartus mức chip"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `chip_de0nano`, lớp mỏng nối `top_fpga` với chân board DE0-Nano. Hợp đồng cấp hệ thống ở `docs/system/soc_spec.md` (BLK-SOC-001); lõi SoC ở `docs/ip/top_fpga/top_fpga_spec.md` (BLK-TOPFPGA-001).

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `CHK` kiểm tra đã chạy · `ASM` giả định · `DEP` phụ thuộc · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`chip_de0nano` là module đỉnh của bitstream cho board Terasic DE0-Nano (Cyclone IV E EP4CE22F17C6). Nó không chứa logic của SoC mà chỉ làm bốn việc (D59, D101):

- **Clock:** PLL (`chip_pll`, primitive `altpll` khi tổng hợp bằng Quartus) đổi `CLOCK_50` thành `clk_sys = 50 MHz × ClkMult / ClkDiv`; mặc định 4 / 5 nên `clk_sys` = 40 MHz.
- **Reset nguồn:** `KEY[0]` (nhấn = 0) và tín hiệu PLL locked tạo reset nguồn bất đồng bộ đặt, nhả đồng bộ với `clk_sys` qua hai flip-flop (`rst_por_ni` của `top_fpga`).
- **GPIO:** `gpio_in_i[3:0] = SW[3:0]`, `gpio_in_i[4] = ~KEY[1]` (nhấn = 1), các bit còn lại 0; `LED[6:0] = gpio_out_o[6:0]`, `LED[7] = rst_sys_no_o` (sáng khi SoC không ở reset).
- **Khởi động và UART:** `boot_sel_i = SW[0]` (1 = ở lại bộ nạp; 0 = chạy ứng dụng nhúng nếu hợp lệ, không hợp lệ thì vẫn vào bộ nạp); `UART_RXD`/`UART_TXD` nối UART0 ở header GPIO_0 (PIN_C3, PIN_D3; DE0-Nano không có cổng UART nên cần module USB-UART ngoài 3,3 V, tùy chọn). Đường nạp và quan sát chính là JTAG (D80, D107).
- **JTAG:** `u_vjtag` (`sysdbg_vjtag_altera`, bọc `sld_virtual_jtag`, IR 5 bit, instance 0) nối TAP của chip qua USB-Blaster vào cổng quét `jtag_*` của `top_fpga`, nơi có `sysdbg_dtm` + `dmi_axi` (D109). Reset miền quét là `rst_por_n_q`.

**Bao gồm:** PLL, đồng bộ reset, ánh xạ chân. **Không bao gồm:** logic SoC (`top_fpga`); bảng gán chân vật lý (`fpga/de0-nano/DE0_Nano_pins.qsf`, một nguồn); SDRAM, Ethernet, VGA, SD (chưa có IP; chân SDRAM đã có trong bảng chân nhưng chưa nối), logic cầu JTAG (`sysdbg_dtm`, `dmi_axi` nằm trong `top_fpga`); ràng buộc SDC (sinh trong `fpga/de0-nano/synth_soc/run.sh`); bản ASIC (`chip_sky130`, hoãn theo D97).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | Top của bitstream DE0-Nano; chỉ dùng cho FPGA |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D107), Quartus Prime Lite 24.1; PLL `altpll` (Cyclone IV E) |
| Chế độ hoạt động và tải | Vào 50 MHz; ra 40 MHz mặc định. Ibex đứng riêng chỉ đạt 45,2 MHz (D100) nên không dùng 50 MHz |
| Bối cảnh bảo mật / đặc quyền | Không áp dụng: không có logic bảo mật; mọi chân là chân board |
| Phụ thuộc bên ngoài | `top_fpga`; tên cổng theo DE0-Nano User Manual v1.9; bảng chân `fpga/de0-nano/DE0_Nano_pins.qsf` |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | PLL `clk_sys = 50 MHz × ClkMult / ClkDiv` | Bắt buộc | Luôn có | REQ-CLK-001 |
| FEAT-002 | Reset nguồn: đặt bất đồng bộ (KEY[0], PLL chưa khóa), nhả đồng bộ 2 FF | Bắt buộc | Luôn có | REQ-RST-001 |
| FEAT-003 | Ánh xạ SW, KEY vào `gpio_in_i`; `gpio_out_o` ra LED | Bắt buộc | Luôn có | REQ-IO-001, REQ-IO-002 |
| FEAT-004 | `boot_sel_i = SW[0]` | Bắt buộc | Luôn có | REQ-BOOT-001 |
| FEAT-005 | UART0 ↔ `UART_RXD`, `UART_TXD` | Bắt buộc | Luôn có | REQ-IO-003 |
| FEAT-006 | `LED[7]` báo SoC đã thoát reset hệ thống | Bắt buộc | Luôn có | REQ-IO-002 |
| FEAT-007 | Virtual JTAG (`sld_virtual_jtag`) qua USB-Blaster nối cổng quét của `top_fpga` | Bắt buộc | Luôn có | REQ-DBG-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Cấp clock mà Ibex chạy kịp | Tần số thấp hơn Fmax của SoC | 40 MHz < 43,87 MHz | Sai timing, SoC chạy sai | REQ-CLK-001 | D100 |
| FEAT-002 | Nút `KEY[0]` khởi động lại SoC; không chạy khi PLL chưa khóa | Reset sạch, nhả đồng bộ | – | Trạng thái ngẫu nhiên khi bật nguồn | REQ-RST-001 | D70 |
| FEAT-003 | Người dùng đọc SW, bấm KEY và xem LED để kiểm GPIO | Ánh xạ chân cố định | 4 công tắc, 1 nút GPIO (+ 1 nút reset), 8 LED | Firmware đọc nhầm công tắc | REQ-IO-001, 002 | D101 |
| FEAT-004 | Chọn giữa phát triển (bộ nạp) và demo độc lập | `SW[0]` | 1 = bộ nạp, 0 = ứng dụng nhúng | Không chọn được chế độ | REQ-BOOT-001 | D77, D81 |
| FEAT-005 | Nạp chương trình và xem log qua UART ở header GPIO_0 (tùy chọn, cần module USB-UART ngoài) | UART 115 200 baud | – | Không giao tiếp được với PC | REQ-IO-003 | D77 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | Terasic DE0-Nano User Manual v1.9, `docs/references/manuals/DE0-Nano_User_Manual_v1.9.pdf` | Tên và cực tính của `CLOCK_50`, `KEY`, `SW`, `LED`; chân GPIO_0 | Quy định tên cổng và chân; bảng chân `DE0_Nano_pins.qsf` trích từ manual và khớp dự án cũ đã chạy trên kit (TBD-001: UART chưa thử trên board) |
| REF-002 | `docs/ip/top_fpga/top_fpga_spec.md` (BLK-TOPFPGA-001) | Cổng và hợp đồng tích hợp của `top_fpga` | Lõi mà `chip_de0nano` bọc |
| REF-003 | Intel Quartus Prime Lite 24.1, `altpll` (Cyclone IV E) | Tham số `clk0_multiply_by`, `clk0_divide_by`, `inclk0_input_frequency` | Chưa lưu bản gốc vào `docs/references/` (TBD-002) |

## Nguồn sự thật và xử lý mâu thuẫn

1. Tài liệu board (REF-001) quy định tên và chiều chân của board.
2. Quyết định đã chốt (`notes/decisions.md`: D59, D70, D77, D81, D100, D101, D105) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22). Quy ước tên cổng của `chip_de0nano` là ngoại lệ có chủ đích: tên chữ hoa theo manual DE0-Nano (`CLOCK_50`, `KEY`, `SW`...), không theo hậu tố `_i`/`_o` của D22.
4. Danh sách file, tham số, clock, giao tiếp: nguồn duy nhất là manifest `rtl/chip_de0nano/chip_de0nano.yml` (D24). Bảng trong tài liệu phải khớp manifest.
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| Tên cổng DE0-Nano | User Manual v1.9 | Dùng tên cổng của manual | `CLOCK_50`, `KEY[1:0]`, `SW[3:0]`, `LED[7:0]`, `UART_RXD`, `UART_TXD` | Không có (chỉ dùng tập con cổng của board) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-CLK-001 | `clk_sys` **PHẢI** bằng `CLOCK_50 × ClkMult / ClkDiv` (mặc định 4 / 5 = 40 MHz); khi tổng hợp bằng Quartus **PHẢI** dùng `altpll` (`SYNTHESIS_QUARTUS`). Mô hình mô phỏng cho clock đi thẳng và `locked = 1`, bỏ qua `Mult`, `Div`. | D100, D101 | Mọi cấu hình | Tổng hợp Quartus: CHK-QUARTUS, PPA-001; rà soát RTL |
| REQ-RST-001 | `rst_por_ni` **PHẢI** về 0 bất đồng bộ khi `KEY[0] = 0` hoặc PLL chưa khóa, và **PHẢI** nhả đồng bộ với `clk_sys` qua hai flip-flop (nhả muộn ít nhất 2 chu kỳ sau khi cả hai điều kiện hết). | D70 | Mọi cấu hình | Rà soát RTL; **chưa có test mô phỏng** (TBD-003) |
| REQ-IO-001 | `gpio_in_i` **PHẢI** bằng `{27'b0, ~KEY[1], SW[3:0]}`: bit 3:0 từ `SW`, bit 4 từ `KEY[1]` đảo (nhấn = 1), bit 31:5 bằng 0. | D101 | Mọi cấu hình | Rà soát RTL; **chưa có test** (TBD-003) |
| REQ-IO-002 | `LED[6:0] = gpio_out_o[6:0]`, `LED[7] = rst_sys_no_o`; `gpio_out_o[31:7]` và `core_sleep_o` **CÓ THỂ** để hở. | D101 | Mọi cấu hình | Rà soát RTL; chưa có test |
| REQ-IO-003 | `UART_RXD` **PHẢI** nối `uart_rx_i` và `UART_TXD` nối `uart_tx_o` của `top_fpga`. | D77 | Mọi cấu hình | Gián tiếp: bench `top_fpga` nối UART trực tiếp, không qua `chip_de0nano` |
| REQ-BOOT-001 | `boot_sel_i` của `top_fpga` **PHẢI** bằng `SW[0]` (1 = ở lại bộ nạp; 0 = chạy ứng dụng nhúng nếu hợp lệ). | D77, D81 | Mọi cấu hình | Rà soát RTL; hành vi `boot_sel_i` kiểm ở BLK-TOPFPGA-001 (TEST-TS5, TS6) |
| REQ-CFG-001 | `RomWords`, `RomInit`, `SramWords` (mặc định 4096 = 16 KB), `NumCores` (mặc định 1) và `InFifoDepth` (mặc định 1024) **PHẢI** được chuyển cho `top_fpga`; `SocTarget` giữ 0 (D107). | D101 | Mọi cấu hình | Rà soát RTL; Quartus (`soc_40_*`) |
| REQ-PPA-001 | Bitstream **PHẢI** tổng hợp và định tuyến được trên EP4CE22F17C6 (22 320 LE, 66 M9K) với `clk_sys` đạt timing (Fmax ≥ tần số `clk_sys`, Slow 1200mV 85C). | D100 | FPGA | Quartus: PPA-001, PPA-002 |
| REQ-DBG-001 | `u_vjtag` (`IrWidth = 5`, `InstanceIndex = 0`) **PHẢI** nối `tck`, `ir`, `capture`, `shift`, `update`, `tdi`, `tdo` với cổng `jtag_*` của `top_fpga`; `jtag_rst_ni = rst_por_n_q`. File bọc và mô hình mô phỏng khai báo bằng `fpga_rtl`/`fpga_sim` của `sysdbg` (D110). SDC **PHẢI** khai báo `altera_reserved_tck` (100 ns) và tách nhóm bất đồng bộ với `clk_sys`. | D108, D109, D110 | Mọi cấu hình | Lint (mô hình `sld_virtual_jtag_sim`); tổng hợp Quartus; đường quét kiểm ở BLK-TOPFPGA-001 TEST-TJ1, TJ2 (không qua `u_vjtag`); trên board: đã chạy 2026-12-22 (`results/board/`) |
| REQ-VER-001 | `make lint IP=chip_de0nano` **PHẢI** sạch; mỗi waiver có lý do. | CLAUDE.md quy tắc 5 | Mọi | `lint/chip_de0nano.vlt` |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-40-DEV (`soc_40_dev`) | FEAT-001…006; `ClkMult = 4`, `ClkDiv = 5`; ROM `rom_dev.hex` (chỉ bootloader) | Không có | Chân board | Phát triển: nạp qua JTAG hoặc UART, `SW[0] = 1` | Quartus |
| CFG-40-DEMO (`soc_40_demo`) | như trên; ROM `rom_demo.hex` (bootloader + selftest nhúng) | Không có | Chân board | Demo độc lập, `SW[0] = 0` | Quartus |
| CFG-50-DEV (`soc_50_dev`) | `ClkMult = 1`, `ClkDiv = 1` (50 MHz) | Không có | Chân board | Thử 50 MHz của D27 | **Chưa chạy** (có trong `run.sh`, chưa có kết quả; TBD-004) |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_pll` (`chip_pll`) | `altpll`: `CLOCK_50` → `clk_sys`; xuất `locked` | `clk_in_i`; `clk_sys_o`, `locked_o` | CLOCK_50 → CLK-SYS | Không |
| Bộ đồng bộ reset (`rst_por_n_meta_q`, `rst_por_n_q`) | Đặt bất đồng bộ khi `KEY[0] & pll_locked = 0`, nhả qua 2 FF | `KEY[0]`, `pll_locked`; `rst_por_ni` | CLK-SYS | 2 flip-flop |
| Ánh xạ GPIO và LED (gán tổ hợp) | `gpio_in`, `LED` | SW, KEY, `gpio_out`, `rst_sys_no` | CLK-SYS | Không |
| `u_top` (`top_fpga`) | Lõi SoC | Mục 6.2 của BLK-TOPFPGA-001 | CLK-SYS | – |

## Block diagram

![chip_de0nano — vẽ cho đồ án từ rtl/chip_de0nano/chip_de0nano.sv (nguồn docs/ip/chip_de0nano/chip_de0nano_block.dgm.yml)](chip_de0nano_block.svg){width=95%}

Hình không vẽ đường `pll_locked` (vào cả bộ đồng bộ reset và `pll_locked_i` của `top_fpga`) và `rst_sys_no_o` về `LED[7]`; hai đường này nêu ở mục 6.2 và REQ-IO-002.

## Giao dịch và luồng dữ liệu

1. **Bật nguồn:** PLL chưa khóa nên `rst_por_async_n = 0`, hai FF giữ 0; `top_fpga` ở reset.
2. **PLL khóa và `KEY[0]` không nhấn:** `rst_por_async_n = 1`; sau 2 cạnh lên của `clk_sys`, `rst_por_ni = 1`; SYSCTRL nhả `rst_sys_no` sau thêm `ResetCycles + 2` clock; Ibex lấy lệnh từ ROM; `LED[7]` sáng.
3. **Chạy:** `UART_RXD` → `uart_rx_i`; `uart_tx_o` → `UART_TXD`; SW/KEY vào GPIO; `gpio_out_o` ra LED.
4. **Nhấn `KEY[0]`:** `rst_por_async_n` về 0 ngay (bất đồng bộ), SoC reset; thả nút thì nhả đồng bộ như bước 2.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `rst_por_ni` chỉ chuyển 0 → 1 tại cạnh lên của `clk_sys` | Rà soát RTL (đồng bộ nhả hai FF) |
| INV-002 | Khi `KEY[0] = 0` hoặc `pll_locked = 0`, `rst_por_ni = 0` ngay (không chờ clock) | Rà soát RTL; chưa có test |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-CLK | Clock 50 MHz của board (`CLOCK_50`) | Đầu vào | Vào | CLOCK_50 | Bắt buộc | Mọi |
| IF-KEY | Nút nhấn `KEY[1:0]` (nhấn = 0) | Đầu vào | Vào | Bất đồng bộ | Bắt buộc | Mọi |
| IF-SW | Công tắc DIP `SW[3:0]` | Đầu vào | Vào | Bất đồng bộ | Bắt buộc | Mọi |
| IF-LED | `LED[7:0]` | Đầu ra | Ra | CLK-SYS | Bắt buộc | Mọi |
| IF-UART | `UART_RXD`, `UART_TXD` (header GPIO_0, mức 3,3 V, cần module USB-UART ngoài) | Ngoại vi | Vào/ra | Bất đồng bộ / CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest `rtl/chip_de0nano/chip_de0nano.yml` và `rtl/chip_de0nano/chip_de0nano.sv`. Tên cổng theo manual DE0-Nano (ngoại lệ có chủ đích của D22).

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `CLOCK_50` | vào | 1 | Clock 50 MHz của board | – | Clock | – | Cạnh lên; `create_clock` 20 ns | Mọi |
| `KEY` | vào | 2 | Nút nhấn, nhấn = 0. `KEY[0]` = reset; `KEY[1]` vào GPIO bit 4 (đảo) | Bất đồng bộ | Dữ liệu / reset | 1 (không nhấn) | `set_false_path` đầu vào | Mọi |
| `SW` | vào | 4 | Công tắc DIP. `SW[3:0]` vào GPIO bit 3:0; `SW[0]` cũng là `boot_sel_i` | Bất đồng bộ | Dữ liệu | – | `set_false_path` đầu vào | Mọi |
| `LED` | ra | 8 | `{rst_sys_no_o, gpio_out_o[6:0]}`; `LED[7]` sáng khi SoC không ở reset | CLK-SYS | Dữ liệu | `LED[7]` = 0 trong reset | `set_false_path` đầu ra | Mọi |
| `UART_RXD` | vào | 1 | UART0 nhận | Bất đồng bộ | Dữ liệu | 1 (nghỉ) | `set_false_path` đầu vào; đồng bộ trong UART | Mọi |
| `UART_TXD` | ra | 1 | UART0 phát | CLK-SYS | Dữ liệu | 1 (nghỉ) | `set_false_path` đầu ra | Mọi |

Cổng nội bộ nối vào `u_top` (`top_fpga`): `clk_i = clk_sys`, `rst_por_ni`, `pll_locked_i`, `boot_sel_i = SW[0]`, `uart_rx_i`, `uart_tx_o`, `gpio_in_i`, `gpio_out_o`, `core_sleep_o` (để hở), `rst_sys_no_o` (vào `LED[7]`), `jtag_*` (từ `u_vjtag`).

## Hành vi giao thức

Không có giao thức: chỉ nối tín hiệu. Quy ước cực tính: `KEY` nhấn = 0 (theo board), `~KEY[1]` đưa vào GPIO để nhấn = 1.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: `chip_de0nano` không tạo hay chuyển ngắt (ngắt GPIO của `KEY`/`SW` do IP `gpio` xử lý bên trong `top_fpga`) | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Firmware và clock | Ảnh ROM/SRAM nạp vào bitstream **PHẢI** dựng với `SYS_CLK_HZ` bằng tần số `clk_sys` (40 MHz với `ClkMult = 4`, `ClkDiv = 5`); `run.sh` dựng đúng cho từng cấu hình. Ảnh mặc định 50 MHz làm baud UART lệch 20% | Đã chốt; ảnh mô phỏng khác ảnh bitstream (BLK-TOPFPGA-001, ASM-004) |
| Chân board | Tên cổng khớp `DE0_Nano_pins.qsf` (một nguồn); chân không dùng đặt `RESERVE_ALL_UNUSED_PINS` = input tri-state, pull-up yếu | Đã chốt (trong `run.sh`) |
| `SW[0]` | Đặt `SW[0]` trước khi bật nguồn hoặc nhấn reset: `boot_sel` được lấy mẫu qua 2 FF trong SYSCTRL, firmware đọc lúc khởi động | Đã chốt (BLK-BOOT-001) |
| Đổi `ClkMult`, `ClkDiv` | Phải đo lại Fmax; chỉ 40 MHz (4/5) đã đo | Đã chốt; 50 MHz chưa đo (TBD-004) |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLOCK_50 | `CLOCK_50` | Lên | 50 MHz | Dao động của board | Vào PLL | Không gating |
| CLK-SYS | `clk_sys` (nối `clk_i` của `top_fpga`) | Lên | 40 MHz (50 × 4 / 5); Fmax đo 43,87 MHz | `u_pll` (`altpll`, `clk0`) | Cùng nguồn PLL, bù pha `compensate_clock = CLK0` | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | Bất đồng bộ → CLK-SYS | `rst_por_async_n` (`KEY[0] & pll_locked`) | Đặt bất đồng bộ, nhả qua 2 FF (`rst_por_n_meta_q`, `rst_por_n_q`) | Rà soát RTL |
| CDC-002 | Bất đồng bộ → CLK-SYS | `SW`, `KEY[1]` → `gpio_in_i` | Bộ đồng bộ và lọc nằm trong IP `gpio` | BLK-GPIO-001 |
| CDC-003 | Bất đồng bộ → CLK-SYS | `SW[0]` → `boot_sel_i` | 2 FF trong SYSCTRL | BLK-SYSCTRL-001 |
| CDC-004 | Bất đồng bộ → CLK-SYS | `UART_RXD` | Đồng bộ trong IP `uart` | BLK-UART-001 |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-POR | `rst_por_ni` (tạo từ `KEY[0]` và `pll_locked`) | Tích cực mức thấp | Bất đồng bộ đặt, đồng bộ nhả (2 FF) | `top_fpga` (vào SYSCTRL) | 2 cạnh lên `clk_sys` sau khi `KEY[0] = 1` và PLL đã khóa | Hai FF reset về 0 |

## Power intent

Không áp dụng: một miền nguồn.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong `rtl/chip_de0nano/chip_de0nano.yml` (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `ClkMult` | Hệ số nhân PLL | 4 | ≥ 1 (hợp lệ theo giới hạn PLL của Cyclone IV E) | – | `ClkDiv` | `clk_sys` = 50 MHz × `ClkMult` / `ClkDiv` |
| `ClkDiv` | Hệ số chia PLL | 5 | ≥ 1 | – | `ClkMult` | như trên |
| `RomWords` | Số word BootROM | 4096 | Lũy thừa 2 | word | – | Chuyển cho `top_fpga` |
| `RomInit` | File hex khởi tạo BootROM | `""` | Đường dẫn hoặc rỗng | – | `util/romgen.py`, `fw/` | Chuyển cho `top_fpga`; `run.sh` đặt bằng `set_parameter` |

Mô hình mô phỏng của `chip_pll` bỏ qua `ClkMult`, `ClkDiv` (clock đi thẳng); chỉ bản Quartus áp dụng.

# Biểu diễn dữ liệu và số học

Không áp dụng: chỉ nối tín hiệu. Ánh xạ bit của GPIO: bit 0…3 = `SW[0…3]`; bit 4 = `~KEY[1]`; bit 5…31 = 0 (vào); bit 0…6 → `LED[0…6]` (ra); bit 7…31 không nối chân.

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM. Bộ đồng bộ reset có hai trạng thái: **giữ reset** (cả hai FF = 0) và **đã nhả** (cả hai FF = 1); chuyển sang đã nhả sau hai cạnh lên `clk_sys` khi điều kiện đặt hết; về giữ reset ngay khi điều kiện đặt xuất hiện.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Cấp nguồn | PLL khóa, nhả reset | `LED[7]` sáng sau khi SYSCTRL nhả | Thời gian khóa PLL + 2 + `ResetCycles + 2` chu kỳ |
| OP-002 | Nhấn `KEY[0]` | Reset toàn SoC | `LED[7]` tắt trong reset, sáng lại khi thả | 2 chu kỳ sau khi thả + reset hệ thống |
| OP-003 | Đặt `SW[0]` | `boot_sel_i` đổi | Lần khởi động sau chọn chế độ tương ứng | Lấy mẫu lúc khởi động |

## Hành vi theo cycle

Không áp dụng: không có waveform riêng (TBD-005).

## Phân xử, đệm và thông lượng

Không áp dụng.

## Bộ nhớ và lưu trữ

Không áp dụng: `chip_de0nano` không chứa bộ nhớ (ROM, SRAM nằm trong `top_fpga`).

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: IP không có thanh ghi; bị điều khiển bằng chân board.

## Trình tự lập trình

Không áp dụng. Quy trình người dùng: đặt `SW[0]`, nhấn `KEY[0]` rồi thả, theo dõi UART và LED (xem `docs/guides/huong_dan_nap_va_su_dung_fpga.pdf`).

## Kết nối thanh ghi với thiết kế

Không áp dụng.

## Hành vi truy cập bus

Không áp dụng.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | PLL không khóa | `pll_locked = 0` giữ SoC ở reset; `LED[7]` tắt | Không | Kiểm nguồn clock, cấp nguồn lại | – |
| ERR-002 | `KEY[0]` nhấn | SoC reset | Không | Thả nút | – |

# Hiệu năng, công suất và diện tích

Nguồn: `results/syn_fpga/soc_summary.csv` (cột `top` = `chip_de0nano`; commit `96d02b4-dirty`; Quartus Prime Lite `24.1std.0 Build 1077`; lệnh `fpga/de0-nano/synth_soc/run.sh`; EP4CE115F29C7 (board cũ, trước D107); `ClkMult = 4`, `ClkDiv = 5`). Số liệu mức chip trùng số liệu mức `top_fpga` vì `chip_de0nano` chỉ thêm 2 FF và dây nối (`soc_40_demo_hier.txt`: `chip_pll:u_pll` 0 LE).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | LE, FF, M9K, MULT9 | Vừa EP4CE22F17C6 (≤ 22 320 LE, ≤ 66 M9K) | `soc_40_dev`, `soc_40_demo` | Quartus fitter | **Chưa đo trên EP4CE22.** Số đo cũ trên EP4CE115 (cấu hình cũ NumCores = 4, SRAM 64 KB): 39 670 LE, 19 339 FF, 111 M9K, 2 MULT9, 810 240 bit nhớ (hai cấu hình giống nhau) | Mục tiêu |
| PPA-002 | Fmax `clk_sys` | Lớn hơn 40 MHz | Slow 1200mV 85C | Quartus STA | 43,87 MHz; slack setup +2,206 ns ở 40 MHz | Cứng |
| PPA-003 | Fmax ở 50 MHz (D27) | ≥ 50 MHz | `soc_50_dev` | Quartus STA | **Chưa chạy** (TBD-004) | Cứng (D27), chưa đo |
| PPA-004 | Công suất | – | – | – | **Chưa đo** | – |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22). Lint sạch: Verilator `-Wall`, Verible lint, Verible format; Icarus elaborate bỏ qua (chứa mã vendor). `chip_de0nano.sv` dùng instance viết tay cho `u_pll` và `u_top`.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `chip_de0nano` | Top bitstream | – (đỉnh) | CLOCK_50, CLK-SYS | Chân board |
| `chip_pll` | PLL (`altpll` / mô hình hành vi) | `chip_de0nano` / `u_pll` | CLOCK_50 → CLK-SYS | `clk_in_i`, `clk_sys_o`, `locked_o` |
| `top_fpga` | Lõi SoC | `chip_de0nano` / `u_top` | CLK-SYS | Mục 6.2 của BLK-TOPFPGA-001 |

Khai báo `depends`: `top_fpga`; `rtl`: `chip_pll.sv`, `chip_de0nano.sv`.

## Giả định tổng hợp

`altpll` chỉ bật khi định nghĩa `SYNTHESIS_QUARTUS` (do `run.sh` truyền cho sv2v); mô phỏng và lint dùng mô hình hành vi. Primitive riêng của Intel chỉ nằm trong `chip_pll.sv` (REQ-CFG-002 của BLK-SOC-001 cho phép ở lớp board). Không latch, không tri-state; reset đặt bất đồng bộ nhả đồng bộ.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

`chip_de0nano` **chưa có testbench riêng**: bench `dv/top_fpga/` khởi tạo `top_fpga` trực tiếp (không qua `chip_de0nano`), nên PLL, đồng bộ reset và ánh xạ chân board chưa được mô phỏng. Kiểm chứng hiện có là hai việc đã chạy thật:

| Mã kiểm tra | Yêu cầu | Nội dung | Kết quả mong đợi | Loại | Cấu hình |
|---|---|---|---|---|---|
| CHK-LINT | REQ-VER-001 | `make lint IP=chip_de0nano` | Sạch ở 4 bước | Lint | Mọi |
| CHK-QUARTUS | REQ-CLK-001, REQ-PPA-001 | `fpga/de0-nano/synth_soc/run.sh soc_40_dev soc_40_demo`: sv2v → Quartus (`altpll` thật, bảng chân thật, SDC) | Tổng hợp, fitter và STA hoàn tất; ghi LE, M9K, Fmax | Tổng hợp | CFG-40-DEV, CFG-40-DEMO |
| TEST-TS1…TS6 (gián tiếp) | REQ-BOOT-001 | Bench `top_fpga` (BLK-TOPFPGA-001) | Kiểm hành vi `boot_sel_i` ở `top_fpga`, không kiểm ánh xạ `SW[0]` | Mô phỏng | CFG-DEV, CFG-DEMO |

## Mô hình tham chiếu và vector chính thức

Không áp dụng: không có vector chính thức cho khối ghép board.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA hay coverage (TBD-003) | – |

## Mutation test

Không có (TBD-003): chưa có testbench cho `chip_de0nano` nên chưa chạy mutation. Mutation của phần nối trong lõi nằm ở BLK-TOPFPGA-001 (MUT-S1…S12).

## Kết quả

- **Lint:** `make lint IP=chip_de0nano` chạy ngày 2026-12-19 trên commit `128e21f` (trước D107, chưa chạy lại sau khi đổi sang DE0-Nano): Verilator `-Wall` sạch (waiver `lint/chip_de0nano.vlt`), Icarus bỏ qua (có mã vendor), Verible lint sạch, Verible format sạch. Không ghi vào `results/`. Các waiver (mỗi cái có lý do trong file): giống `lint/top_fpga.vlt`; thêm `UNUSEDSIGNAL` trong `chip_de0nano.sv` (`gpio_out[31:26]` và `core_sleep_o` chưa nối chân); `UNUSEDPARAM` trong `chip_pll.sv` (`Mult`, `Div` chỉ dùng ở nhánh `altpll`); `SYNCASYNCNET` trong `chip_de0nano.sv` (Verilator coi cả vector `KEY` là một mạng, trong khi `KEY[0]` là reset bất đồng bộ và `KEY[3:1]` là dữ liệu GPIO có bộ đồng bộ).
- **Quartus:** 3 dòng trong `results/syn_fpga/soc_summary.csv` (mục 13). `soc_40_dev` 2 lần (09:29 và 09:43), `soc_40_demo` 1 lần (09:57), kết quả giống nhau.
- **Mô phỏng:** không có kết quả riêng cho `chip_de0nano`.
- **Trên board (2026-12-22):** `soc_40_dev` chạy, selftest nạp qua JTAG cho `SELFTEST PASS` (`results/board/`), nên PLL và reset nguồn hoạt động; KEY, SW, LED, UART chưa kiểm riêng.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Không áp dụng cho FPGA |
| Clock / reset khi test | `KEY[0]` là nút reset; mô hình `chip_pll` đi thẳng cho phép mô phỏng không cần PLL |
| Quan sát | LED, UART; `LED[7]` = trạng thái reset hệ thống |

# Tích hợp physical design và timing

## Ràng buộc timing

Nguồn: `fpga/de0-nano/synth_soc/run.sh` sinh `<tên>.sdc` (không giữ trong git).

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLOCK_50 | `CLOCK_50` | Chính | 20 ns (50 MHz) | `derive_clock_uncertainty` | Một nhóm | `create_clock` trong `run.sh` |
| TCK | `altera_reserved_tck` | Chính | 100 ns (USB-Blaster ≤ 6 MHz) | `derive_clock_uncertainty` | Bất đồng bộ với `clk_sys` (`set_clock_groups`); CDC trong `sysdbg_dtm` | `create_clock` trong `run.sh` |
| `clk_sys` | Ra `clk0` của `altpll` | Sinh ra (`derive_pll_clocks`) | 25 ns (40 MHz) | như trên | Một nhóm | `derive_pll_clocks` trong `run.sh` |

## Ngân sách timing giao tiếp

Mọi cổng vào và ra của chip dùng `set_false_path` (mục dưới); `KEY[0]` đi vào đặt bất đồng bộ của hai FF, `SW`, `KEY[1]`, `UART_RXD` được đồng bộ trong IP. Không có ngân sách input/output delay.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| EXC-001 | `set_false_path` | `KEY[*]`, `SW[*]`, `UART_RXD` | – | Mọi | – | Mọi | Đầu vào bất đồng bộ của người dùng, đồng bộ bên trong |
| EXC-002 | `set_false_path` | Mọi | – | `LED[*]`, `UART_TXD` | – | Mọi | Đầu ra không có ràng buộc timing với bên ngoài |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | EP4CE22F17C6; chân từ `fpga/de0-nano/DE0_Nano_pins.qsf`; chân không dùng: input tri-state, pull-up yếu; timing chỉ xem ở mô hình Slow 1200mV 85C |
| ASIC (SKY130, OpenLane2) | Không áp dụng: `chip_de0nano` chỉ cho FPGA; bản ASIC là `chip_sky130` (hoãn, D97) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Không có: chỉ chân board. `SW[0]` cho phép người cầm board ép vào bộ nạp UART (thiết bị phát triển, không phải sản phẩm khóa) | Rà soát |
| Độ tin cậy | Không chạy khi PLL chưa khóa; reset nhả đồng bộ | REQ-RST-001 (chưa test) |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-CLK-001 | `u_pll`, `chip_pll` | CHK-QUARTUS, PPA-002 | Tổng hợp, rà soát | CFG-40-DEV, CFG-40-DEMO | Tổng hợp xong; `clk_sys` 40 MHz đạt (Fmax 43,87 MHz) (`results/syn_fpga/soc_summary.csv`) |
| REQ-RST-001 | `rst_por_n_meta_q`, `rst_por_n_q` | Rà soát | Rà soát | Mọi | Chưa có test mô phỏng; chưa chạy trên board |
| REQ-IO-001 | `gpio_in` | Rà soát | Rà soát | Mọi | Chưa có test |
| REQ-IO-002 | `LED` | Rà soát | Rà soát | Mọi | Chưa có test |
| REQ-IO-003 | `UART_RXD`, `UART_TXD` | Gián tiếp (bench `top_fpga` nối UART trực tiếp) | Rà soát | Mọi | Chưa có test qua `chip_de0nano` |
| REQ-BOOT-001 | `boot_sel_i` | Rà soát; TEST-TS5, TS6 của `top_fpga` | Rà soát, mô phỏng | Mọi | `top_fpga` PASS; ánh xạ `SW[0]` chưa test |
| REQ-CFG-001 | `u_top` (tham số) | CHK-QUARTUS | Tổng hợp | CFG-40-* | Tổng hợp xong với `RomInit` khác nhau |
| REQ-PPA-001 | Toàn bitstream | PPA-001, PPA-002 | Quartus | CFG-40-DEV, CFG-40-DEMO | EP4CE22: 21 807 LE, 10 750 FF, 51 M9K, 2 MULT9; Fmax 47,1 MHz (`soc_40_dev`, commit `85ddc90-dirty`); `soc_40_demo` chưa tổng hợp lại |
| REQ-DBG-001 | `u_vjtag` | Lint; Quartus; TEST-TJ1, TJ2 của `top_fpga` | Lint, tổng hợp, mô phỏng | Mọi | Lint sạch; chạy trên board 2026-12-22 (`results/board/`) |
| REQ-VER-001 | `lint/chip_de0nano.vlt` | CHK-LINT | Lint | Mọi | Sạch (2026-12-19, commit `128e21f`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | `KEY` và `SW` ở mức logic theo manual DE0-Nano (nhấn = 0) | Cực tính GPIO | Chưa đối chiếu chân (TBD-001) |
| ASM-002 | Giả định | PLL `altpll` khóa trước khi người dùng nhả `KEY[0]`; `locked` giữ reset tới khi khóa | Reset | Chưa kiểm trên board |
| DEP-001 | Phụ thuộc | `top_fpga` (BLK-TOPFPGA-001) và mọi IP bên dưới | Mọi yêu cầu | Đã có |
| DEP-002 | Phụ thuộc | Bảng chân `fpga/de0-nano/DE0_Nano_pins.qsf`; sv2v 0.0.13, Quartus 24.1 | Tổng hợp | Đã có |
| D59 | Quyết định | Một SoC cho FPGA và ASIC; khác biệt đích ở lớp `chip_*` | Cấu trúc | Đã chốt |
| D70 | Quyết định | `rst_por_ni` nhả đồng bộ do `chip_*` bảo đảm | REQ-RST-001 | Đã chốt |
| D77, D81 | Quyết định | ROM + UART, `SW[0]` chọn khởi động | REQ-BOOT-001 | Đã chốt |
| D100 | Quyết định | Ibex 45,2 MHz độc lập; clock hệ thống thấp hơn 50 MHz | `ClkMult`, `ClkDiv` | Đã chốt |
| D101 | Quyết định | Tách `top_fpga` và `chip_de0nano` | Cấu trúc | Đã chốt |
| D105 | Quyết định | Cây thư mục mới | Đường dẫn | Đã chốt |
| TBD-001 | Chưa quyết | Đối chiếu từng chân với manual v1.9 và `DE0_Nano_pins.qsf`; đối chiếu cực tính | Dẫn chứng | Trước khi nạp board |
| TBD-002 | Chưa quyết | Tải tài liệu `altpll` / Cyclone IV Device Handbook vào `docs/references/` (cùng TBD-SOC-001) | Dẫn chứng REF-003 | Trước khi nộp báo cáo |
| TBD-003 | Chưa quyết | Testbench cho `chip_de0nano` (mô hình PLL, reset 2 FF, ánh xạ SW/KEY/LED, UART) và mutation | REQ-RST-001, REQ-IO-* | Nếu cần trước khi nạp board |
| TBD-004 | Chưa chạy | Cấu hình `soc_50_dev` (50 MHz) và quyết định chính thức hạ clock 50 → 40 MHz (D27 vs D100) | PPA-003 | Trước báo cáo |
| TBD-005 | Chưa quyết | Waveform WaveDrom | Tài liệu | Sau khi có hạ tầng |
| TBD-006 | Chưa kiểm | Trên board mới kiểm PLL, reset nguồn, JTAG (2026-12-22); chưa kiểm KEY, SW, LED, UART; công suất chưa đo; timing chỉ ở góc Slow 85C | Độ tin cậy | Sau lần nạp board đầu |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| `clk_sys` | Clock hệ thống 40 MHz do PLL tạo |
| `altpll` | Primitive PLL của Intel (Cyclone IV E) |
| `KEY`, `SW`, `LED` | Nút nhấn, công tắc DIP, LED xanh của DE0-Nano |
| `rst_por_ni` | Reset nguồn của `top_fpga`, tích cực mức thấp |
| SDC | Synopsys Design Constraints, ràng buộc timing của Quartus TimeQuest |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D59, D70, D77, D81, D100, D101, D105 trong `notes/decisions.md`.
