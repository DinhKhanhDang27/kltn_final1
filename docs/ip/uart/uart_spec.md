---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "uart"
subtitle: "UART0: 8N1 full duplex, baud NCO 16 bit, FIFO TX/RX 16 byte, APB4, năm nguồn ngắt"
doc_id: "BLK-UART-001"
version: "0.2"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "uart (top; RTL, kiểm chứng và lint đã làm; chưa tổng hợp FPGA)"
ip_version: "0.1.0"
ip_status: "verified"
manifest: "rtl/uart/uart.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29): yêu cầu, giao tiếp, thanh ghi, lỗi, kiểm chứng; chốt thiết kế D49, D60, D61, D62; RTL, DV (19 test, 7 nhóm) và mutation đã chạy"
  - version: "0.2"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `uart`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-UART*` nhóm test · `M*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

**Trạng thái tài liệu (v0.1):** RTL đã cài, kiểm chứng theo hợp đồng này đã chạy (kết quả ở mục "Kết quả"), lint sạch. Chưa tổng hợp Quartus (phiên chính làm một lượt cho cả 5 ngoại vi, D55), chưa có SVA/coverage chức năng và chưa vẽ waveform WaveDrom (TBD-001, TBD-002).

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`uart` là UART0 của SoC: cổng console 115200 8N1 cho firmware bare-metal của Ibex, kênh UART bootloader (SW[17], spec SoC mục 10) và chế độ demo "gõ chuỗi, board trả SHA-256" (spec SoC mục 12). Thiết kế tự viết, gọn, theo kiểu OpenTitan UART (D49), không tương thích 16550.

Hành vi quan sát được:

- Phát: ghi byte vào `WDATA` rồi bộ phát gửi khung 8N1 ở baud đã cấu hình; FIFO TX 16 byte.
- Thu: bộ thu đồng bộ đường vào, lấy mẫu giữa bit, đẩy byte đúng vào FIFO RX 16 byte; báo `rx_overflow` khi FIFO đầy, `rx_frame_err` khi stop bit sai.
- Baud: `nco = 2^20 · baud / f_clk` (reset 2416 = 115200 @ 50 MHz).
- Loopback nội bộ để kiểm tra phần cứng và phần mềm không cần dây.
- Năm nguồn ngắt gộp thành một `irq_o` mức (PLIC nguồn 1).

**Bao gồm:** bộ NCO, bộ phát, bộ thu, hai FIFO, khối thanh ghi APB, logic ngắt. **Không bao gồm:** parity, 5 đến 7 bit dữ liệu, 2 bit stop, điều khiển luồng RTS/CTS, break phát ra, timeout RX, DMA (đều không cần cho đồ án, xem D49, D60); bộ giải mã địa chỉ và PLIC (thuộc crossbar và `rv_plic`, làm ở bước ghép SoC).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V Ibex + SHA-256, ngoại vi APB (D49, spec SoC mục 4 và 8) |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7); ASIC: SKY130 sky130_fd_sc_hd (D13) |
| Chế độ hoạt động và tải | Một clock `clk_sys` 50 MHz (D27); baud thực tế 9600 đến 921600 (kiểm chứng); tối đa lý thuyết nco = 65535 |
| Bối cảnh bảo mật / đặc quyền | Không có biên bảo mật; mọi byte đi qua UART là dữ liệu không tin cậy (firmware kiểm tra) |
| Phụ thuộc bên ngoài | `apb_pkg`, `prim_fifo_sync` (D39); đường nối tiếp ngoài qua chân board |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Phát 8N1 từ FIFO TX | Bắt buộc | Luôn có | REQ-FUNC-001, REQ-FUNC-002 |
| FEAT-002 | Thu 8N1, lấy mẫu x16 giữa bit, chịu lệch baud | Bắt buộc | Luôn có | REQ-FUNC-003, REQ-FUNC-004, REQ-FUNC-005 |
| FEAT-003 | Phát hiện lỗi khung và break | Bắt buộc | Luôn có | REQ-FUNC-006 |
| FEAT-004 | FIFO TX/RX 16 byte, xử lý đầy | Bắt buộc | Luôn có | REQ-FUNC-007, REQ-FUNC-012, REQ-FUNC-013 |
| FEAT-005 | Watermark, ngắt, mặt nạ | Bắt buộc | Luôn có | REQ-FUNC-008, REQ-FUNC-009 |
| FEAT-006 | Loopback nội bộ | Bắt buộc | Luôn có | REQ-FUNC-010 |
| FEAT-007 | Cho phép phát/thu, trạng thái | Bắt buộc | Luôn có | REQ-FUNC-011, REQ-FUNC-014 |
| FEAT-008 | Thanh ghi APB4 sinh tự động | Bắt buộc | Luôn có | REQ-REG-001, REQ-REG-002 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | In log, trả SHA-256 ra terminal | 8N1 đúng, baud đúng | 115200 baud | Terminal hiện ký tự rác | REQ-FUNC-001, REQ-FUNC-002 | D49, spec SoC mục 12 |
| FEAT-002 | Nhận lệnh, nạp ELF/bin qua UART bootloader | Không mất, không đảo byte; chịu lệch xung PC/USB-UART | Lệch baud tới ±2% | Firmware nạp sai, treo bootloader | REQ-FUNC-003..005 | spec SoC mục 10 |
| FEAT-003 | Phát hiện cáp rút, sai baud | Cờ lỗi khung, không byte rác | 1 lỗi cho 1 break | Bootloader nhận byte rác khi cáp nhiễu | REQ-FUNC-006 | D60 |
| FEAT-004 | Đệm giữa ngắt và vòng lặp chính | FIFO đủ cho một lần phục vụ ngắt | 16 byte = 1,4 ms @ 115200 | Mất byte khi ngắt chậm | REQ-FUNC-007 | D49 |
| FEAT-005 | Ngắt thay cho polling | Watermark cấu hình được | txilvl, rxilvl 0..16 | CPU phải quay vòng | REQ-FUNC-008, 009 | D61 |
| FEAT-006 | Tự kiểm lúc bring-up | RX nghe TX không cần dây | Loopback | Khó tách lỗi phần cứng/phần mềm | REQ-FUNC-010 | D61 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | AMBA APB Protocol Specification, ARM IHI 0024E (`docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf`) | Giao tiếp thanh ghi (APB4, PSTRB, PSLVERR) | Thẩm quyền cho giao thức APB; hiện thực ở `uart_reg_top` (reggen) |
| REF-002 | OpenTitan UART (`docs/references/opensource/opentitan_uart/SPEC.md`, REF-OTUART-001) | Công thức NCO, lấy mẫu x16, ngưỡng dung sai | Tham khảo thiết kế, không phải chuẩn |
| REF-003 | Không có chuẩn chính thức cho khung UART 8N1 | – | Xem dưới đây |

**Không có chuẩn chính thức cho khung 8N1.** EIA/TIA-232 chỉ quy định tín hiệu điện, không quy định khung ký tự bất đồng bộ; khung "start 0, 8 bit LSB trước, stop 1" là quy ước công nghiệp. Vì vậy tài liệu này tự định nghĩa khung (mục "Biểu diễn dữ liệu") và kiểm chứng bằng **mô hình Python độc lập ở mức bit** (`dv/uart/test_uart.py`: `frame_levels`, `decode_trace`), viết theo định nghĩa trong tài liệu này, không dùng tín hiệu nội bộ nào của RTL và không dùng mã của RTL; mô hình phát/thu theo thời gian thực (ns), dùng dung sai tham chiếu của OpenTitan (REF-002). Đây là điểm yếu đã biết của bằng chứng: mô hình và RTL cùng do một tác giả viết; mutation test (mục Kiểm chứng) bù một phần.

## Nguồn sự thật và xử lý mâu thuẫn

1. Giao thức APB do REF-001 quy định.
2. Quyết định đã chốt (`notes/decisions.md`: D49, D60, D61, D62) quy định hành vi riêng của UART.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/uart/uart.yml` (D24).
5. Thanh ghi: nguồn duy nhất là `rtl/uart/uart_regs.yml` (D25); bảng trong mục Thanh ghi do reggen sinh.
6. Mâu thuẫn được giải quyết bằng một quyết định trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB | IHI0024E, APB4 | Completer (subordinate) | PSTRB, PSLVERR; PREADY luôn 1 | Không (do reggen sinh) |
| UART 8N1 | Quy ước công nghiệp | Một cổng | Không parity, 1 stop | Không có chuẩn để đối chiếu |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Bộ phát **PHẢI** gửi mỗi byte thành khung: start 0, 8 bit dữ liệu LSB trước, stop 1; mức nghỉ của `uart_tx_o` là 1 | Định nghĩa khung (D49) | Mọi baud | Mô phỏng, TEST-UART2 |
| REQ-FUNC-002 | Baud thực **PHẢI** bằng `f_clk · nco / 2^20`; mỗi bit **PHẢI** dài 16 tick x16; hai khung liên tiếp (FIFO còn byte) **PHẢI** cách đúng 160 tick (sai lệch tối đa 2 clock) và mọi sườn **PHẢI** nằm trong 0,1 bit so với lưới bit | D49, D60 | nco 201..19327 đã kiểm | Mô phỏng, mô hình giải mã thời gian, TEST-UART2 |
| REQ-FUNC-003 | Bộ thu **PHẢI** nhận đúng mọi byte 0x00..0xFF của khung 8N1 ở baud danh nghĩa (đường vào đi qua bộ đồng bộ 2 FF), theo đúng thứ tự | D49, D60 | Mọi baud | Mô phỏng, TEST-UART3 |
| REQ-FUNC-004 | Bộ thu **PHẢI** nhận đúng khi bộ phát ngoài lệch baud ±2%; **NÊN** chịu được ±4% | REF-002 (±2,5% mỗi phía), D60 | 115200 | Mô phỏng, TEST-UART3 |
| REQ-FUNC-005 | Xung thấp hẹp hơn nửa bit trên đường rảnh **PHẢI** bị bỏ qua: không byte, không cờ lỗi | D60 | Mọi baud | Mô phỏng, TEST-UART3 |
| REQ-FUNC-006 | Khi bit stop đọc ra 0, bộ thu **PHẢI** bỏ byte, đặt `INTR_STATE.rx_frame_err`; đường giữ thấp nhiều bit (break) **PHẢI** sinh đúng một lỗi và không sinh byte rác; khung đúng kế tiếp **PHẢI** vẫn nhận được | D60 | Mọi baud | Mô phỏng, TEST-UART3 |
| REQ-FUNC-007 | FIFO TX và RX **PHẢI** chứa 16 byte, giữ thứ tự. Ghi `WDATA` khi FIFO TX đầy **PHẢI** bỏ byte mới; byte nhận được khi FIFO RX đầy **PHẢI** bị bỏ, giữ nguyên 16 byte cũ, và đặt `rx_overflow` | D49, D62 | Luôn | Mô phỏng, TEST-UART2, TEST-UART3 |
| REQ-FUNC-008 | `tx_watermark` **PHẢI** đúng khi mức TX < `txilvl`; `rx_watermark` khi mức RX >= `rxilvl`; `tx_empty` khi FIFO TX rỗng; đều là sự kiện mức (bit đặt lại mỗi cycle khi điều kiện đúng); ngưỡng 0..17 và 31 đã quét | D61 | Luôn | Mô phỏng, TEST-UART4 |
| REQ-FUNC-009 | `INTR_STATE` **PHẢI** w1c: ghi 0 không đổi, ghi 1 xóa bit sự kiện xung; sự kiện mức chỉ xóa được khi điều kiện hết. `irq_o` **PHẢI** bằng `\|(INTR_STATE & INTR_ENABLE)` | D61 | Luôn | Mô phỏng, TEST-UART6 |
| REQ-FUNC-010 | Với `CTRL.loopback = 1`, bộ thu **PHẢI** nhận đúng đường ra của bộ phát và bỏ qua `uart_rx_i`; `uart_tx_o` **PHẢI** vẫn phát; với `loopback = 0` bộ thu **KHÔNG ĐƯỢC** nghe bộ phát | D61 | Mọi baud | Mô phỏng, TEST-UART5 |
| REQ-FUNC-011 | `tx_en = 0` **PHẢI** chặn khung mới (khung đang gửi gửi xong, byte kế nằm lại FIFO); `rx_en = 0` **PHẢI** bỏ qua đường vào và hủy khung đang thu | D62 | Luôn | Mô phỏng, TEST-UART2, TEST-UART3 |
| REQ-FUNC-012 | `FIFO_CTRL.rxrst` **PHẢI** chỉ xóa FIFO RX, `txrst` chỉ xóa FIFO TX (không cắt byte đang gửi) | D62 | Luôn | Mô phỏng, TEST-UART2, TEST-UART4 |
| REQ-FUNC-013 | Đọc `RDATA` khi FIFO RX rỗng **PHẢI** trả 0 và không có tác dụng phụ | D62 | Luôn | Mô phỏng, TEST-UART4 |
| REQ-FUNC-014 | `STATUS` và `FIFO_STATUS` **PHẢI** phản ánh đúng đầy/rỗng/rảnh và mức FIFO; `txidle` chỉ lên khi FIFO TX rỗng và khung cuối đã gửi xong | D62 | Luôn | Mô phỏng, TEST-UART2, TEST-UART3, TEST-UART4 |
| REQ-REG-001 | Sau reset, thanh ghi **PHẢI** có giá trị ở mục "Thanh ghi"; `CTRL.nco` = 2416, `FIFO_CTRL` ngưỡng = 1, mọi `tx_en`/`rx_en`/`loopback` = 0, `uart_tx_o` = 1, `irq_o` = 0 | D25, D62 | Luôn | Mô phỏng, TEST-UART1 |
| REQ-REG-002 | Thanh ghi **PHẢI** đúng kiểu truy cập (rw giữ đúng bit khai báo, ro bỏ qua ghi, wo đọc ra 0, w1p đọc ra 0); địa chỉ không căn word hoặc `PSTRB != 4'b1111` khi ghi **PHẢI** trả `PSLVERR` và không đổi trạng thái | REF-001, D25 | Luôn | Mô phỏng, TEST-UART1 |
| REQ-RTL-001 | RTL **PHẢI** sạch Verilator `-Wall`, Icarus elaborate, Verible lowRISC và định dạng; waiver có lý do trong `lint/` | D22, CLAUDE.md quy tắc 5 | Luôn | `make lint IP=uart` |
| REQ-VER-001 | Mutation test **PHẢI** bắt 100% mutant (tối thiểu 12) | CLAUDE.md quy tắc 6 | Luôn | `make mutate IP=uart` |
| REQ-PPA-001 | Diện tích và Fmax trên EP4CE22F17C6 **NÊN** được đo và ghi vào `results/syn_fpga/` | CLAUDE.md quy tắc 7 | FPGA | Quartus (TBD-003) |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-BASE | FEAT-001..FEAT-008 | Không có | APB 32 bit, chân rx/tx, `irq_o` | Cấu hình duy nhất; IP không có tham số elaboration (độ sâu FIFO cố định 16, D49) | Mô phỏng mức khối, cấu hình `default` của `dv/uart/uart_tests.yml` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `u_reg_top` (`uart_reg_top`) | Giải mã APB, thanh ghi, sinh xung `wdata_data_qe`, `rdata_re`, `fifo_ctrl_*rst` | APB ↔ `reg2hw`/`hw2reg` | CLK-SYS / RST-SYS | Thanh ghi CTRL, INTR_*, FIFO_CTRL |
| NCO (trong `uart`) | Bộ cộng 16 bit `acc += nco`; tràn → `tick_x16` | `ctrl_nco` → `tick_x16` | CLK-SYS / RST-SYS | `nco_acc_q` 16 bit |
| `u_tx_fifo` (`prim_fifo_sync`) | FIFO TX 16 x 8 bit | `WDATA` → `u_tx` | CLK-SYS / RST-SYS | 16 byte |
| `u_tx` (`uart_tx`) | Gửi khung 8N1, nối khung liên tiếp | FIFO TX → `uart_tx_o` | CLK-SYS / RST-SYS | trạng thái khung, thanh ghi dịch, mức chân |
| `u_rx` (`uart_rx`) | Đồng bộ, bắt start, lấy mẫu giữa bit, kiểm stop | `uart_rx_i` (hoặc loopback) → FIFO RX | CLK-SYS / RST-SYS | FSM 4 trạng thái, thanh ghi dịch, 3 FF đồng bộ |
| `u_rx_fifo` (`prim_fifo_sync`) | FIFO RX 16 x 8 bit | `u_rx` → `RDATA` | CLK-SYS / RST-SYS | 16 byte |
| Logic ngắt (trong `uart`) | Chuyển mức FIFO, overflow, frame_err thành `INTR_STATE_set`; tạo `irq_o` | → `hw2reg`, `irq_o` | CLK-SYS | Không có (bit nằm trong `u_reg_top`) |

## Block diagram

![IP uart — tổng quan: thanh ghi APB4, NCO, đường phát, đường thu, khối ngắt (nguồn docs/ip/uart/uart_block.dgm.yml)](uart_block.svg){width=94%}

Đường phát, đường thu và khối trạng thái, ngắt được vẽ chi tiết ở ba hình sau.

![IP uart — đường phát: u_tx_fifo, u_tx, NCO (từ RTL rtl/uart; nguồn docs/ip/uart/uart_tx.dgm.yml)](uart_tx.svg){width=100%}

![IP uart — đường thu: mux loopback, u_rx, u_rx_fifo (từ RTL rtl/uart; nguồn docs/ip/uart/uart_rx.dgm.yml)](uart_rx.svg){width=100%}

![IP uart — trạng thái và ngắt: nguồn sự kiện, INTR_STATE, irq_o (từ RTL rtl/uart; nguồn docs/ip/uart/uart_intr.dgm.yml)](uart_intr.svg){width=85%}

## Giao dịch và luồng dữ liệu

- **Phát:** CPU ghi `WDATA` → `wdata_data_qe` → `u_tx_fifo` (ghi). Khi `tx_en = 1`, FIFO có byte (`rvalid`) và `tick_x16` đến, `u_tx` lấy byte (pop), kéo `uart_tx_o` xuống 0 (start) rồi dịch 8 bit, stop. Ở tick cuối của bit stop, nếu FIFO còn byte thì start khung kế ngay tại tick đó.
- **Thu:** `uart_rx_i` (hoặc đường ra của `u_tx` khi loopback) qua `sync1`, `sync2`, `sync3`. Thấy sườn xuống (`sync3 = 1`, `sync2 = 0`) lúc rảnh và `rx_en = 1`: đếm 8 tick, kiểm start còn thấp, rồi mỗi 16 tick lấy mẫu `sync2` (8 bit dữ liệu, rồi stop). Stop = 1: đẩy byte vào `u_rx_fifo` (đủ chỗ) hoặc đặt `rx_overflow` (đầy). Stop = 0: đặt `rx_frame_err`.
- **Đọc:** CPU đọc `RDATA` (trả đầu FIFO, hoặc 0 nếu rỗng); 1 cycle sau lần đọc hợp lệ, `rdata_re` pop FIFO.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Mỗi bit của khung phát dài đúng 16 tick x16; khung liên tiếp cách đúng 160 tick | `check_tx` (khoảng start-start) trong TEST-UART2, TEST-UART5; mutant M4, M6 |
| INV-002 | Số byte đưa vào FIFO RX = số khung có stop = 1 và còn chỗ; không byte nào đảo thứ tự | TEST-UART3 (so từng byte), TEST-UART7 |
| INV-003 | `irq_o` = hàm của `INTR_STATE` và `INTR_ENABLE`, không có đường khác | TEST-UART6 |
| INV-004 | Sau khung lỗi, không nhận khung mới tới khi đường lên 1 rồi xuống lại | TEST-UART3 (break), mutant M12 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-APB | AMBA APB4 (IHI0024E), `apb_pkg::apb_req_t/apb_rsp_t` | Completer | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-SERIAL | UART 8N1 hai dây | – | `uart_rx_i` vào, `uart_tx_o` ra | Không đồng bộ (đồng bộ nội bộ) | Bắt buộc | Mọi cấu hình |
| IF-IRQ | Ngắt mức | Nguồn | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock hệ thống | CLK-SYS | Clock | – | Cạnh lên | Mọi cấu hình |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | RST-SYS | Reset | – | – | Mọi cấu hình |
| `apb_req_i` | vào | 74 (`apb_req_t`: psel, penable, pwrite, paddr 32, pwdata 32, pstrb 4, pprot 3) | Yêu cầu APB | CLK-SYS | Dữ liệu | 0 | Cạnh lên | Mọi cấu hình |
| `apb_rsp_o` | ra | 34 (`apb_rsp_t`: pready, prdata 32, pslverr) | Phản hồi APB | CLK-SYS | Dữ liệu | pready = 1 | Cạnh lên | Mọi cấu hình |
| `uart_rx_i` | vào | 1 | Đường thu nối tiếp | Bất đồng bộ | Dữ liệu | 1 (nghỉ) | Qua 2 FF đồng bộ | Mọi cấu hình |
| `uart_tx_o` | ra | 1 | Đường phát nối tiếp | CLK-SYS (thanh ghi) | Dữ liệu | 1 (nghỉ) | Đổi mức ở cạnh lên, tại tick x16 | Mọi cấu hình |
| `irq_o` | ra | 1 | Ngắt mức tới PLIC nguồn 1 | CLK-SYS | Ngắt | 0 | Mức | Mọi cấu hình |

## Hành vi giao thức

APB4: `PREADY` luôn 1 (không wait state), giao dịch xong ở pha access. `PSLVERR = 1` khi địa chỉ không căn word hoặc ghi với `PSTRB != 4'b1111`; giao dịch lỗi không đổi thanh ghi, đọc ra 0. Bit địa chỉ từ bit 5 trở lên bị bỏ qua (cửa sổ thanh ghi 32 byte, crossbar giải mã 4 KB nên cửa sổ lặp lại trong 4 KB; hành vi này của reggen, D62). Nối tiếp: mức nghỉ 1; khung 10 bit start, d0..d7, stop.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `INTR_STATE.tx_watermark` | Mức (D61) | mức TX < `txilvl` | Ghi 1 khi điều kiện đã hết | `INTR_ENABLE.tx_watermark` | Không | Đặt trong 1 cycle sau reset |
| `INTR_STATE.rx_watermark` | Mức | mức RX >= `rxilvl` | Ghi 1 khi điều kiện đã hết | `INTR_ENABLE.rx_watermark` | Không | 0 |
| `INTR_STATE.tx_empty` | Mức | FIFO TX rỗng | Ghi 1 khi điều kiện đã hết | `INTR_ENABLE.tx_empty` | Không | Đặt trong 1 cycle sau reset |
| `INTR_STATE.rx_overflow` | Xung dính | Byte nhận xong khi FIFO RX đầy | Ghi 1 | `INTR_ENABLE.rx_overflow` | Không | 0 |
| `INTR_STATE.rx_frame_err` | Xung dính | Bit stop = 0 | Ghi 1 | `INTR_ENABLE.rx_frame_err` | Không | 0 |
| `irq_o` | Mức, tích cực cao | OR của năm nguồn đã cho phép | Hết mọi nguồn đã cho phép | Không có ưu tiên | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Địa chỉ | Bên tích hợp **PHẢI** đặt UART0 tại `0x4000_0000`, cửa sổ 4 KB, `paddr` nối trực tiếp (không trừ base) | Đã chốt (spec SoC mục 4) |
| Ngắt | `irq_o` **PHẢI** nối PLIC nguồn 1 | Đã chốt |
| Clock | `clk_i` **PHẢI** là clk_sys 50 MHz; đổi tần số thì firmware **PHẢI** tính lại `nco` | Đã chốt (D27) |
| Chân | `uart_rx_i` **PHẢI** đi qua ô I/O (pull-up hoặc nối chip USB-UART); `uart_tx_o` ra chân board | Đã chốt |
| Reset | `rst_ni` **PHẢI** là `rst_sys_no` của SYSCTRL (D52) | Đã chốt (nối khi ghép SoC) |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 | Không | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| CDC-001 | Chân ngoài → CLK-SYS | `uart_rx_i` | 2 FF (`sync1_q`, `sync2_q`), thêm `sync3_q` để bắt sườn | Mô phỏng chỉ kiểm chức năng; metastability không mô phỏng được, kiểm bằng rà soát RTL |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ (đặt), nhả theo bên tích hợp | Toàn IP (thanh ghi, FIFO, bộ phát/thu, NCO) | Đồng bộ với CLK-SYS ở mức SoC | Theo `rtl/uart/uart_regs.yml`; đường nối tiếp: `sync*` = 1, `uart_tx_o` = 1 |

## Power intent

Không áp dụng.

# Tham số và cấu hình elaboration

Manifest `uart.yml` không có tham số. Độ sâu FIFO (16), độ rộng NCO (16) và khung 8N1 là hằng số của thiết kế (D49). Nếu sau này cần đổi độ sâu FIFO thì mở tham số `FifoDepth` (lũy thừa 2, `prim_fifo_sync`) và cập nhật `LvlW`, các ngưỡng watermark (5 bit) và test.

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| Khung nối tiếp | 10 bit | start 0, d0 trước đến d7, stop 1 | – | – |
| Byte dữ liệu | 8 bit | `WDATA[7:0]`, `RDATA[7:0]`; bit 31:8 đọc ra 0, ghi bỏ qua | – | – |
| `nco` | 16 bit | Không dấu 0..65535; `baud = f_clk · nco / 2^20`; `nco = round(2^20 · baud / f_clk)` | – | Bộ cộng tràn tạo tick; `nco = 0`: không tick (UART im) |
| Mức FIFO | 5 bit | 0..16 | – | Không tràn (đầy thì bỏ) |
| Ngưỡng watermark | 5 bit | 0..31 (có nghĩa 0..17; 31 = không bao giờ cho `rx_watermark`, luôn cho `tx_watermark`) | – | Không |

Sai số baud do làm tròn `nco` (đã tính cho f_clk = 50 MHz): 9600 → nco 201, 9584,4 baud (−0,16%); 57600 → 1208, 57601,9 (+0,003%); 115200 → 2416, 115203,9 (+0,003%); 230400 → 4832, 230407,7; 460800 → 9664, 460815,4; 921600 → 19327, 921583,2 (−0,002%). Mọi giá trị đều trong ±2% (yêu cầu REQ-FUNC-004 chia cho sai số của phía kia).

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

**Bộ phát (`uart_tx`):** hai trạng thái `active` (rảnh / đang gửi), bộ đếm tick trong bit `cnt` (0..15) và chỉ số bit `bit` (0 start, 1..8 dữ liệu, 9 stop). Mọi chuyển trạng thái xảy ra ở cạnh clock có `tick_x16`.

| Trạng thái | Điều kiện | Hành động | Trạng thái kế |
|---|---|---|---|
| Rảnh | `tx_en` và FIFO có byte | Pop, nạp thanh ghi dịch, `uart_tx_o` ← 0, `cnt` ← 0, `bit` ← 0 | Đang gửi |
| Đang gửi | `cnt` < 15 | `cnt` + 1 | Đang gửi |
| Đang gửi | `cnt` = 15 và `bit` < 9 | `bit` + 1; mức chân ← `d[bit]` hoặc 1 khi vào bit 9 | Đang gửi |
| Đang gửi | `cnt` = 15 và `bit` = 9 | Mức chân ← 1; nếu `tx_en` và FIFO có byte thì pop và start khung kế ngay | Rảnh hoặc Đang gửi |

**Bộ thu (`uart_rx`):** `StIdle`, `StStart`, `StData`, `StStop`; `rx_en = 0` đưa về `StIdle` ở mọi trạng thái.

| Trạng thái | Điều kiện | Hành động | Trạng thái kế |
|---|---|---|---|
| `StIdle` | Sườn xuống (`sync3 = 1`, `sync2 = 0`) | `cnt` ← 0 | `StStart` |
| `StStart` | Tick, `cnt` < 7 | `cnt` + 1 | `StStart` |
| `StStart` | Tick, `cnt` = 7, `sync2 = 0` | `cnt` ← 0, `bit` ← 0 | `StData` |
| `StStart` | Tick, `cnt` = 7, `sync2 = 1` | Bỏ (nhiễu hẹp) | `StIdle` |
| `StData` | Tick, `cnt` = 15 | Dịch `sync2` vào MSB của thanh ghi dịch (LSB đến trước); `bit` + 1; `bit` = 7 thì sang stop | `StData` / `StStop` |
| `StStop` | Tick, `cnt` = 15 | `sync2 = 1`: đẩy byte (xung `wvalid_o`); `sync2 = 0`: xung `frame_err_o` | `StIdle` |

Mẫu đầu tiên của bit dữ liệu 0 lấy 16 tick sau điểm kiểm start, tức giữa bit; sai số lấy mẫu tối đa 1 tick x16 (1/16 bit) do pha giữa sườn xuống và tick. Từ đó giới hạn lý thuyết lệch baud: mẫu stop ở 151..152 tick sau sườn start so với cửa sổ stop [144(1+e), 160(1+e)] cho e trong khoảng ±4,9%; test dùng ±4%.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 | Ghi `WDATA`, FIFO TX chưa đầy | Đẩy byte vào FIFO TX | Byte được gửi khi `tx_en = 1` | Pop tại tick x16 kế tiếp; khung bắt đầu ngay |
| OP-002 | Ghi `WDATA`, FIFO TX đầy | Bỏ byte | Không lỗi, mức vẫn 16 | – |
| OP-003 | Đọc `RDATA`, FIFO RX có byte | Trả đầu FIFO; xung `rdata_re` pop 1 cycle sau | Mức RX − 1 | Đọc kế tiếp thấy byte sau |
| OP-004 | Đọc `RDATA`, FIFO RX rỗng | Trả 0 | Không đổi | – |
| OP-005 | Ghi `FIFO_CTRL.rxrst` / `txrst` = 1 | Xóa FIFO tương ứng | Mức = 0 | 1 cycle |
| OP-006 | Ghi `INTR_STATE` bit = 1 | Xóa bit nếu không có sự kiện cùng cycle (set thắng) | Bit = 0 hoặc vẫn 1 nếu điều kiện mức còn | 1 cycle |

## Hành vi theo cycle

Chưa có waveform WaveDrom (TBD-002). Thời gian chính: tick x16 mỗi `65536/nco` clock (trung bình), bit = 16 tick, khung = 160 tick. Ở 115200 baud, nco = 2416: tick mỗi 27,12 clock, bit 433,9 clock (8,68 µs), khung 4339 clock (86,8 µs).

## Phân xử, đệm và thông lượng

Thông lượng tối đa của đường phát bằng baud/10 byte/s (11,5 KB/s ở 115200), không có khe giữa hai khung khi FIFO còn byte. FIFO 16 byte đệm 1,39 ms ở 115200. Thời gian từ lúc `rx_watermark` lên tới lúc FIFO RX đầy bằng (16 − `rxilvl`) · 86,8 µs ở 115200. `prim_fifo_sync` có độ trễ 2 cycle từ ghi tới `rvalid`; mức (`depth_o`) cập nhật sau 1 cycle, và đường APB (tối thiểu 3 cycle giữa hai giao dịch) che độ trễ này nên `RDATA` không bao giờ thấy FIFO "có mức nhưng chưa có dữ liệu" (nếu có thì trả 0, REQ-FUNC-013).

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-TX | FIFO | 16 × 8 | 1 ghi, 1 đọc FWFT | 1 cycle | – | Con trỏ về 0 | Không | `prim_fifo_sync`; Quartus có thể suy ra M9K hoặc LE (số liệu ở TBD-003) |
| MEM-RX | FIFO | 16 × 8 | 1 ghi, 1 đọc FWFT | 1 cycle | – | Con trỏ về 0 | Không | `prim_fifo_sync` |

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

`rtl/uart/uart_regs.yml` (D25) sinh `rtl/uart/uart_reg_pkg.sv`, `rtl/uart/uart_reg_top.sv`, `sw/include/uart_regs.h` và bảng dưới đây. Base `0x4000_0000`, cửa sổ thanh ghi 32 byte (`addr_width` 5).

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/uart/uart_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `INTR_STATE` | Trạng thái ngắt (w1c). tx_watermark, rx_watermark, tx_empty là sự kiện MỨC: bit được đặt lại mỗi cycle khi điều kiện còn đúng nên không xóa được cho tới khi điều kiện hết; rx_overflow và rx_frame_err là sự kiện XUNG, dính tới khi ghi 1 |
| `0x004` | `INTR_ENABLE` | Cho phép ngắt; irq_o = |(INTR_STATE & INTR_ENABLE) |
| `0x008` | `CTRL` | Điều khiển. nco = 2^20 * baud / f_clk (115200 @ 50 MHz = 2416, giá trị reset) |
| `0x00c` | `STATUS` | Trạng thái |
| `0x010` | `RDATA` | Byte ở đầu FIFO RX. Đọc thanh ghi này lấy byte ra khỏi FIFO; đọc khi rỗng trả 0 và không có tác dụng (đọc tạo xung `_re`) |
| `0x014` | `WDATA` | Ghi một byte vào FIFO TX; khi FIFO đầy byte bị bỏ |
| `0x018` | `FIFO_CTRL` | Xóa FIFO và ngưỡng watermark (số byte, 0..16) |
| `0x01c` | `FIFO_STATUS` | Mức FIFO hiện tại (0..16) |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `INTR_STATE` | `rx_frame_err` | 4 | W1C | `0x0` | bit stop đọc ra 0: byte bị bỏ, không vào FIFO RX |
| `INTR_STATE` | `rx_overflow` | 3 | W1C | `0x0` | một byte nhận xong khi FIFO RX đầy: byte bị bỏ |
| `INTR_STATE` | `tx_empty` | 2 | W1C | `0x0` | FIFO TX rỗng (bộ dịch có thể còn đang gửi byte cuối; xem STATUS.txidle) |
| `INTR_STATE` | `rx_watermark` | 1 | W1C | `0x0` | mức FIFO RX >= FIFO_CTRL.rxilvl |
| `INTR_STATE` | `tx_watermark` | 0 | W1C | `0x0` | mức FIFO TX < FIFO_CTRL.txilvl |
| `INTR_ENABLE` | `rx_frame_err` | 4 | RW | `0x0` | cho phép rx_frame_err |
| `INTR_ENABLE` | `rx_overflow` | 3 | RW | `0x0` | cho phép rx_overflow |
| `INTR_ENABLE` | `tx_empty` | 2 | RW | `0x0` | cho phép tx_empty |
| `INTR_ENABLE` | `rx_watermark` | 1 | RW | `0x0` | cho phép rx_watermark |
| `INTR_ENABLE` | `tx_watermark` | 0 | RW | `0x0` | cho phép tx_watermark |
| `CTRL` | `nco` | 31:16 | RW | `0x970` | bước cộng của bộ NCO 16 bit; tick x16 mỗi lần tràn |
| `CTRL` | `loopback` | 2 | RW | `0x0` | 1 = bộ thu nhận trực tiếp tín hiệu của bộ phát thay vì chân uart_rx_i; chân uart_tx_o vẫn phát |
| `CTRL` | `rx_en` | 1 | RW | `0x0` | 1 = bộ thu hoạt động; xuống 0 giữa chừng thì bỏ khung đang thu |
| `CTRL` | `tx_en` | 0 | RW | `0x0` | 1 = bộ phát bắt đầu byte mới khi FIFO TX có dữ liệu; 0 = byte đang gửi vẫn gửi xong, byte kế nằm lại trong FIFO |
| `STATUS` | `rxidle` | 5 | RO | `0x0` | bộ thu không đang thu khung |
| `STATUS` | `rxempty` | 4 | RO | `0x0` | FIFO RX rỗng |
| `STATUS` | `rxfull` | 3 | RO | `0x0` | FIFO RX đầy |
| `STATUS` | `txidle` | 2 | RO | `0x0` | FIFO TX rỗng và bộ phát không đang gửi khung |
| `STATUS` | `txempty` | 1 | RO | `0x0` | FIFO TX rỗng |
| `STATUS` | `txfull` | 0 | RO | `0x0` | FIFO TX đầy (ghi WDATA bị bỏ) |
| `RDATA` | `data` | 7:0 | RO | `0x0` | byte nhận được (0 nếu FIFO RX rỗng) |
| `WDATA` | `data` | 7:0 | WO | `0x0` | byte cần gửi; mỗi lần ghi là một lần đẩy |
| `FIFO_CTRL` | `txilvl` | 11:7 | RW | `0x1` | tx_watermark khi mức FIFO TX < txilvl |
| `FIFO_CTRL` | `rxilvl` | 6:2 | RW | `0x1` | rx_watermark khi mức FIFO RX >= rxilvl |
| `FIFO_CTRL` | `txrst` | 1 | W1P | `0x0` | ghi 1: xóa FIFO TX (byte đang gửi vẫn gửi xong) |
| `FIFO_CTRL` | `rxrst` | 0 | W1P | `0x0` | ghi 1: xóa FIFO RX |
| `FIFO_STATUS` | `rxlvl` | 20:16 | RO | `0x0` | số byte trong FIFO RX |
| `FIFO_STATUS` | `txlvl` | 4:0 | RO | `0x0` | số byte trong FIFO TX |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. Cấu hình: ghi `CTRL` với `nco = 2^20 · baud / f_clk` (dùng số học 64 bit), `tx_en = 1`, `rx_en = 1`. Ví dụ 115200 @ 50 MHz: `CTRL = (2416 << 16) | 3 = 0x0970_0003`.
2. Tùy chọn: ghi `FIFO_CTRL.txilvl`/`rxilvl`, rồi `INTR_ENABLE`.
3. Gửi: đọc `STATUS.txfull`; nếu 0 thì ghi `WDATA`. Chờ gửi hết: đọc `STATUS.txidle = 1`.
4. Nhận (polling): đọc `STATUS.rxempty`; nếu 0 thì đọc `RDATA`. Nhận (ngắt): trong trình phục vụ, đọc `FIFO_STATUS.rxlvl` rồi đọc `RDATA` đúng chừng đó lần, sau đó ghi 1 vào `INTR_STATE.rx_watermark` (xóa được khi mức đã dưới ngưỡng).
5. Lỗi: `INTR_STATE.rx_overflow` nghĩa là đã mất byte; `rx_frame_err` nghĩa là khung hỏng (sai baud hoặc break). Xóa bằng ghi 1.

## Kết nối thanh ghi với thiết kế

| Trường | Tín hiệu RTL |
|---|---|
| `CTRL.nco` | `reg2hw.ctrl_nco` → bộ cộng NCO |
| `CTRL.tx_en`, `rx_en` | `uart_tx.en_i`, `uart_rx.en_i` |
| `CTRL.loopback` | mux đường thu `rx_line` |
| `WDATA.data` (+ `_qe`) | `wdata_i`, `wvalid_i` của FIFO TX |
| `RDATA.data`, `rdata_re` | đầu ra FIFO RX (che bằng `rvalid`), `rready_i` của FIFO RX |
| `FIFO_CTRL.rxrst`, `txrst` | `clr_i` của FIFO RX, FIFO TX |
| `FIFO_CTRL.rxilvl`, `txilvl` | so sánh với mức FIFO ở logic ngắt |
| `INTR_STATE_*_set` | `hw2reg` từ logic ngắt (mức hoặc xung) |
| `STATUS`, `FIFO_STATUS` | `hw2reg` từ mức FIFO và trạng thái bộ phát/thu |

## Hành vi truy cập bus

Không wait state. `PSLVERR` khi địa chỉ không căn word hoặc ghi có `PSTRB != 4'b1111`. Ghi vào thanh ghi `ro` bị bỏ qua, không lỗi. Đọc `RDATA` có tác dụng phụ (pop) nên bộ phận debug và bus không **NÊN** đọc `RDATA` ngoài ý muốn.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Byte nhận xong khi FIFO RX đầy | Byte mới bị bỏ, 16 byte cũ giữ nguyên; `INTR_STATE.rx_overflow` = 1 | `rx_overflow` | Ghi 1 vào `INTR_STATE.rx_overflow`; đọc hết FIFO | 0 |
| ERR-002 | Bit stop đọc ra 0 | Byte bị bỏ; `INTR_STATE.rx_frame_err` = 1; break chỉ một lần | `rx_frame_err` | Ghi 1 | 0 |
| ERR-003 | Ghi `WDATA` khi FIFO TX đầy | Byte bị bỏ, không cờ (firmware kiểm `STATUS.txfull`) | Không | – | – |
| ERR-004 | APB: địa chỉ không căn word, hoặc ghi `PSTRB != 4'b1111` | `PSLVERR = 1`, không đổi trạng thái | Không | – | – |

# Hiệu năng, công suất và diện tích

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Baud tối đa kiểm chứng | 921600 | f_clk = 50 MHz | cocotb (TEST-UART2, UART3) | Đạt (mục Kết quả) | Mục tiêu |
| PPA-002 | LE / Fmax (FPGA) | Chưa đặt ngưỡng | EP4CE22F17C6, Slow 85C | Quartus | Chưa đo (TBD-003) | Mục tiêu |
| PPA-003 | Công suất | Không áp dụng | – | – | – | – |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22). `make lint IP=uart` sạch: Verilator `-Wall` (waiver `lint/uart.vlt`), Icarus elaborate, Verible lowRISC, định dạng. Top `uart.sv` dùng Emacs AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `uart` | Top: NCO, hai FIFO, logic ngắt, mux loopback | – | CLK-SYS | APB, nối tiếp, `irq_o` |
| `uart_reg_top` | Thanh ghi APB (reggen) | `u_reg_top` | CLK-SYS | `reg2hw`/`hw2reg` |
| `uart_reg_pkg` | Kiểu và hằng (reggen) | – | – | – |
| `uart_tx` | Bộ phát | `u_tx` | CLK-SYS | FIFO TX, `tick_x16`, `uart_tx_o` |
| `uart_rx` | Bộ thu | `u_rx` | CLK-SYS | `rx_line`, `tick_x16`, FIFO RX |
| `prim_fifo_sync` | FIFO (D39) | `u_tx_fifo`, `u_rx_fifo` | CLK-SYS | valid/ready |

## Giả định tổng hợp

Reset bất đồng bộ (`negedge rst_ni`), không latch, không primitive riêng của vendor. Đầu ra `uart_tx_o` là đầu ra thanh ghi (không glitch). Bộ nhớ FIFO có thể suy ra M9K hoặc LE tùy Quartus; thiết kế không phụ thuộc.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Bench `uart` (cocotb, Icarus và Verilator), mô hình bit-level độc lập viết bằng Python (`dv/uart/test_uart.py`). Mô hình phát (`frame_levels`, `send_byte`) lái `uart_rx_i` theo thời gian thực ở baud và sai số tùy ý; mô hình thu (`decode_trace`) giải mã `uart_tx_o` từ dạng sóng, kiểm start/stop, độ lệch sườn so với lưới bit (< 0,1 bit) và khoảng cách start-start đúng 160 tick x16 (±2 clock).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-UART1 | REQ-REG-001, REQ-REG-002 | `test_reset_values`: đọc mọi thanh ghi sau reset. `test_reg_access`: ghi 0xFFFFFFFF/mẫu vào rw, ro, wo, w1p, w1c; PSLVERR cho địa chỉ không căn và `PSTRB` thiếu | Giá trị reset đúng; mặt nạ bit đúng; ro/wo/w1p đúng; lỗi bus không đổi trạng thái | Có định hướng | CFG-BASE |
| TEST-UART2 | REQ-FUNC-001, 002, 007, 011, 012, 014 | `test_tx_frames_115200` (8 byte biên + 7 ngẫu nhiên, 115200); `test_tx_bauds` (57600, 921600, 9600, 230400); `test_tx_status_flags` (txidle chỉ lên khi khung xong, tx_empty theo FIFO); `test_tx_en_gating` (tx_en = 0, tắt giữa khung); `test_tx_fifo_full_and_reset` (17 byte, txrst, txrst giữa khung) | Dạng sóng khớp mô hình: byte, start/stop, sườn, khoảng cách khung; FIFO TX giữ 16 byte | Có định hướng | CFG-BASE |
| TEST-UART3 | REQ-FUNC-003..007, 011, 014 | `test_rx_basic` (biên + ngẫu nhiên, 115200, khung liên tiếp); `test_rx_bauds` (4 baud); `test_rx_baud_tolerance` (−4%, −2%, 0, +2%, +4%); `test_rx_glitch` (0,1; 0,25; 0,4 bit); `test_rx_frame_err` (stop = 0, break 25 bit); `test_rx_overflow` (17 khung không đọc); `test_rx_en_gating` | Byte đúng thứ tự; không cờ lỗi khi không có lỗi; cờ lỗi đúng; 16 byte đầu nguyên vẹn khi tràn | Có định hướng | CFG-BASE |
| TEST-UART4 | REQ-FUNC-008, 012, 013 | `test_watermarks` (quét ngưỡng 0..17, 31 tại mức RX 0, 1, 5, 16 và TX 0, 1, 7, 16; tính dính của sự kiện mức); `test_fifo_reset_and_empty_read` (rxrst/txrst độc lập, đọc `RDATA` rỗng) | Cờ watermark/empty đúng hàm của mức và ngưỡng; xóa đúng FIFO | Có định hướng | CFG-BASE |
| TEST-UART5 | REQ-FUNC-010 | `test_loopback` (115200 và 921600, `uart_rx_i` dao động ngẫu nhiên; rồi loopback = 0) | Nhận đúng byte đã phát; chân tx vẫn phát đúng; loopback = 0 thì RX rỗng | Có định hướng + nhiễu | CFG-BASE |
| TEST-UART6 | REQ-FUNC-009 | `test_irq_sources`: từng nguồn với mặt nạ bật/tắt, xóa w1c khi điều kiện mức còn/hết, overflow xóa được khi FIFO còn đầy | `irq_o` đúng từng bước | Có định hướng | CFG-BASE |
| TEST-UART7 | REQ-FUNC-002..004, 007 | `test_random_duplex`: 3 hạt giống, baud ngẫu nhiên (115200..921600), lệch ±2%, khe ngẫu nhiên, phát và thu đồng thời, firmware giả lập với độ trễ ngẫu nhiên | RX khớp byte đã gửi, TX khớp dạng sóng, không cờ lỗi | Ngẫu nhiên | CFG-BASE |

## Mô hình tham chiếu và vector chính thức

Không có vector chính thức cho khung 8N1 (xem mục Tài liệu chuẩn). Đối chiếu bằng mô hình độc lập nói trên. Công thức `nco` và dung sai lấy từ tài liệu OpenTitan (REF-002) và được tính lại ở mục "Biểu diễn dữ liệu". Hằng `F_CLK`, `nco_for`, `spacing_ns` trong test là bản viết lại độc lập của công thức trong tài liệu, không đọc từ RTL.

## Assertion và coverage

Chưa có SVA và coverage chức năng (TBD-001). Bù bằng kiểm tra tại chỗ trong test (INV-001..INV-004) và mutation.

## Mutation test

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| M1..M29 | Xem `dv/uart/uart_mutants.yml` (mỗi mutant có `note`). Nhóm: bộ phát (start, stop, thứ tự bit, nối khung, `tx_en`, độ dài bit); bộ thu (mẫu sớm/muộn/stop, thứ tự bit, kiểm stop, lọc nhiễu, bắt sườn, `rx_en`, số bit); top (NCO, overflow, watermark, loopback, RDATA rỗng, txidle, rxrst, mặt nạ ngắt, cờ đầy, đặt cờ) | Mỗi mutant bị ít nhất một test của bench `uart` bắt (kết quả ở mục Kết quả); mutant → test cụ thể xem log `make mutate` |

Nguồn: `dv/uart/uart_mutants.yml`; chạy `make mutate IP=uart`. Mutant tương đương: không có trong danh sách. Đã cân nhắc và không đưa vào: bỏ FF đồng bộ thứ nhất `sync1_q` (không quan sát được trong mô phỏng hai trạng thái, vì không có metastability; được kiểm bằng rà soát, xem CDC-001).

## Kết quả

Chạy trên cây làm việc cơ sở commit `379960a` (có thay đổi chưa commit của IP này; commit của IP được tạo sau khi chạy). Nguồn: `results/sim/uart/summary.csv` (kèm phiên bản simulator và lệnh). Các dòng FAIL cũ trong file là các lần chạy lặp trong lúc phát triển (đã sửa test), giữ nguyên để truy vết.

| Hạng mục | Lệnh | Kết quả |
|---|---|---|
| Mô phỏng đầy đủ, Icarus Verilog 13.0 | `make sim IP=uart SUITE=full` | 19 test, 7 nhóm TEST-UART1..UART7: 19 PASS, 0 FAIL (100 s) |
| Mô phỏng đầy đủ, Verilator 5.054 | `make sim IP=uart SUITE=full` | 19 PASS, 0 FAIL (30 s) |
| Mutation | `make mutate IP=uart` | 29 / 29 mutant bị bắt; không có mutant tương đương trong danh sách |
| Lint | `make lint` | `uart`: Verilator `-Wall` (waiver `lint/uart.vlt`), Icarus elaborate, Verible lint, Verible format: sạch |
| Kiểm tra sinh tự động | `make check` | Mọi file sinh khớp manifest; 49 test của util PASS |

Số liệu đã kiểm: baud 9600, 57600, 115200, 230400, 921600 cho phát và thu; thu chịu lệch baud −4%, −2%, 0, +2%, +4% (115200). Chưa có số tổng hợp (TBD-003), chưa có SVA và coverage (TBD-001).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Không có yêu cầu riêng ở giai đoạn này; mọi thanh ghi dùng reset bất đồng bộ nên tương thích scan |
| Clock / reset khi test | Một clock, một reset; loopback nội bộ cho phép tự kiểm sau tổng hợp mà không cần dây ngoài |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz) | Theo SoC | Một nhóm | SDC cấp SoC (chưa có ở mức IP) |

## Ngân sách timing giao tiếp

`uart_rx_i` là đầu vào bất đồng bộ: đặt `set_false_path` từ chân vào tới `sync1_q` (hoặc đánh dấu bộ đồng bộ). `uart_tx_o` ra từ thanh ghi. Đường APB và `irq_o` theo ràng buộc SoC.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| TX-001 | `set_false_path` | `uart_rx_i` | – | `u_rx/sync1_q` | – | Mọi chế độ | Đầu vào bất đồng bộ, đã đồng bộ 2 FF (CDC-001); áp dụng ở SDC cấp SoC |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Chân `uart_rx_i`, `uart_tx_o` gán vào header GPIO_0 của DE0-Nano (cấp SoC, cần module USB-UART ngoài; DE0-Nano không có cổng UART, D107) |
| ASIC (SKY130, OpenLane2) | Ô I/O của chân nối tiếp do cấp SoC; IP không có macro riêng |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | UART nhận dữ liệu không tin cậy từ bên ngoài; IP không diễn giải dữ liệu. Tràn FIFO được báo, không làm hỏng trạng thái | REQ-FUNC-007, ERR-001 |
| Xóa bí mật | Không có bí mật trong UART (khóa HMAC nằm trong keyring của `sha256_cluster`); firmware **KHÔNG NÊN** in khóa ra UART | Không áp dụng |
| Độ tin cậy | Break và nhiễu không sinh byte rác hoặc lỗi lặp vô hạn | REQ-FUNC-005, REQ-FUNC-006 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `uart_tx.sv` | TEST-UART2, TEST-UART5, TEST-UART7; M1, M2, M3 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-002 | `uart_tx.sv`, NCO trong `uart.sv` | TEST-UART2, TEST-UART7; M4, M6, M16 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-003 | `uart_rx.sv` | TEST-UART3, TEST-UART7; M9, M14 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-004 | `uart_rx.sv` | TEST-UART3 (`test_rx_baud_tolerance`); M7, M8, M15 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-005 | `uart_rx.sv` | TEST-UART3 (`test_rx_glitch`); M11 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-006 | `uart_rx.sv`, `uart.sv` | TEST-UART3 (`test_rx_frame_err`); M10, M12, M28 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-007 | `uart.sv`, `prim_fifo_sync` | TEST-UART2, TEST-UART3 (`test_rx_overflow`); M17, M26, M27 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-008 | `uart.sv` | TEST-UART4 (`test_watermarks`); M18, M19, M29 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-009 | `uart.sv`, `uart_reg_top.sv` | TEST-UART6; M25 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-010 | `uart.sv` | TEST-UART5; M20, M21 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-011 | `uart_tx.sv`, `uart_rx.sv` | TEST-UART2 (`test_tx_en_gating`), TEST-UART3 (`test_rx_en_gating`); M5, M13 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-012 | `uart.sv` | TEST-UART2, TEST-UART4 (`test_fifo_reset_and_empty_read`); M24 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-013 | `uart.sv` | TEST-UART4; M22 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-FUNC-014 | `uart.sv` | TEST-UART2 (`test_tx_status_flags`), TEST-UART3, TEST-UART4; M23, M26, M27 | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-REG-001 | `uart_reg_top.sv` | TEST-UART1 (`test_reset_values`) | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-REG-002 | `uart_reg_top.sv` | TEST-UART1 (`test_reg_access`) | Mô phỏng | CFG-BASE | PASS (full: Icarus và Verilator, `results/sim/uart/summary.csv`) |
| REQ-RTL-001 | toàn bộ `rtl/` | `make lint IP=uart` | Lint | – | Sạch (`make lint`) |
| REQ-VER-001 | `dv/uart/uart_mutants.yml` | `make mutate IP=uart` | Mutation | CFG-BASE | 29/29 bị bắt |
| REQ-PPA-001 | toàn bộ | Quartus | Tổng hợp | FPGA | Chưa chạy (TBD-003) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Đầu kia của đường nối tiếp là UART 8N1 chuẩn, lệch baud trong ±2% | Giới hạn REQ-FUNC-004 | Đã xác nhận bằng test ±4% |
| ASM-002 | Giả định | f_clk = 50 MHz; đổi clock thì tính lại `nco` | Giá trị reset 2416 | Mở (đổi nếu D27 đổi) |
| DEP-001 | Phụ thuộc | `prim_fifo_sync` (D39), `apb_pkg` | Hành vi FIFO (FWFT, độ trễ 2 cycle) | Đã kiểm chứng riêng |
| D49 | Quyết định | UART0 tự thiết kế gọn kiểu OpenTitan, 8N1 cố định | Kiến trúc tổng thể | Đã chốt |
| D60 | Quyết định | Tick x16 chung, RX lấy mẫu giữa bit, bắt khung theo sườn xuống, break một lỗi, dung sai ±2% (kiểm ±4%) | Bộ phát/thu | Đã chốt |
| D61 | Quyết định | Sự kiện mức/xung của ngắt, ngưỡng theo số byte, loopback giữ chân phát | Ngắt, thanh ghi | Đã chốt |
| D62 | Quyết định | Ngữ nghĩa FIFO đầy, `txempty` khác `txidle`, `tx_en`/`rx_en`, reset `nco` | Hành vi FIFO và trạng thái | Đã chốt |
| TBD-001 | Chưa quyết | SVA và coverage chức năng cho UART | Mức tin cậy kiểm chứng | Mở, ưu tiên thấp |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho khung TX/RX và start nhiễu | Tài liệu | Mở |
| TBD-003 | Chưa quyết | Số LE/Fmax trên EP4CE22F17C6 (phiên chính tổng hợp một lượt, D55) | REQ-PPA-001 | Mở |
| TBD-004 | Chưa quyết | Driver C cho UART0 (dùng `sw/include/uart_regs.h` do reggen sinh) | Firmware | Mở (làm ở bước firmware) |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| NCO | Numerically Controlled Oscillator: bộ cộng tích lũy, tràn thì tạo tick |
| tick x16 | Xung 1 cycle với tần số 16 lần baud |
| 8N1 | 8 bit dữ liệu, không parity, 1 bit stop |
| Break | Đường giữ ở mức 0 lâu hơn một khung |
| FWFT | First-word fall-through (đầu FIFO có sẵn ở đầu ra) |
| Sự kiện mức / xung | Bit ngắt được phần cứng đặt lại mỗi cycle khi điều kiện đúng / chỉ một lần khi xảy ra |

# Tài liệu làm cơ sở cho template

1. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
2. Template đặc tả tham khảo của đồ án (`docs/templates/spec/`, D21).
3. Quyết định về manifest IP (D24) và mô tả thanh ghi (D25) trong `notes/decisions.md`.
