---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "OpenTitan UART"
subtitle: "UART full duplex của OpenTitan Earl Grey: baud NCO 16 bit, lấy mẫu RX x16, FIFO TX 32 / RX 64 byte, bus TL-UL"
doc_id: "REF-OTUART-001"
version: "1.0"
date: "2026-12-14"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "uart (hw/ip/uart)"
source_url: "https://github.com/lowRISC/opentitan"
commit: "6a46099a5589717605c62a2a966fafc918a6bbf1 (2026-12-14)"
clone_date: "2026-12-14 (sparse: chỉ hw/ip/uart)"
upstream_author: "lowRISC CIC, dự án OpenTitan (Google và các đối tác)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: hw/ip/uart/doc/block_diagram.svg (kèm bản PNG dựng từ SVG để chèn vào PDF)"
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template chuẩn (D21): tóm tắt kiến trúc UART của OpenTitan, bảng so sánh với `uart` của đồ án (D49, D60..D62)"
---

# Giới thiệu

## Mục đích

`uart` của OpenTitan là nguồn tham khảo cho UART0 của đồ án (D49): đồ án tự thiết kế một UART gọn, "kiểu OpenTitan", cùng họ với HMAC đã dùng làm đối chứng (`opentitan_hmac`). Tài liệu này ghi lại những điểm của upstream mà thiết kế đồ án học theo (công thức NCO, lấy mẫu x16 giữa bit, nhóm thanh ghi, ngắt mức/xung) và những điểm đồ án cố ý bỏ hoặc làm khác. Chỉ dùng để đối chiếu và trích dẫn, không đưa vào `hw/ip/` (quy tắc 3).

## Phạm vi

Toàn bộ IP `hw/ip/uart` của upstream (RTL, mô tả thanh ghi, tài liệu, môi trường DV UVM). Đồ án không dùng lại mã; mã của đồ án viết độc lập (`hw/ip/uart/rtl/`).

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| NCO | Numerically Controlled Oscillator: bộ cộng tích lũy tạo tick baud |
| x16 | tần số lấy mẫu = 16 lần baud |
| 8N1 | 8 bit dữ liệu, không parity, 1 bit stop |
| TL-UL | TileLink Uncached Lightweight (bus của OpenTitan) |
| `lsio_trigger` | tín hiệu kích DMA của OpenTitan (không dùng trong đồ án) |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí trong thư mục này |
|---|---|---|
| [1] | README (tính năng, mô tả) | `hw/ip/uart/README.md` |
| [2] | Theory of operation (khung, TX/RX, công thức baud, ngắt) | `hw/ip/uart/doc/theory_of_operation.md` |
| [3] | Bản đồ thanh ghi, hướng dẫn lập trình, giao tiếp | `hw/ip/uart/doc/registers.md`, `programmers_guide.md`, `interfaces.md` |
| [4] | Tài liệu online | https://opentitan.org/book/hw/ip/uart/index.html |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (`hw/ip/uart`) |
| Commit | `6a46099a5589717605c62a2a966fafc918a6bbf1` (2026-12-14) |
| Ngày lấy về | 2026-12-14, `git clone --depth 1 --filter=blob:none --sparse` rồi `sparse-checkout set hw/ip/uart`, đã xóa `.git` lồng bên trong |
| Tác giả | lowRISC CIC, dự án OpenTitan |
| Giấy phép | Apache-2.0 (`LICENSE`) |
| Trạng thái upstream | Đã tape-out trong chip Earl Grey 1.0.0; IP phiên bản 2.1.0, mức D2S/V2S (theo `README.md`) |
| Sửa đổi cục bộ | Không có |
| Phần được giữ lại | Toàn bộ `hw/ip/uart` (RTL, doc, data, dv, lint); thêm `diagrams/` (bản sao hình upstream và bản PNG dựng từ SVG bằng `rsvg-convert`) |

> Mã tham khảo không được chép vào `rtl/` (quy tắc 3, CLAUDE.md). Muốn dùng phải có quyết định trong `notes/decisions.md` và đặt trong `vendor/`.

# Tổng quan

## Tính năng

Theo `README.md` của upstream:

- Giao tiếp hai chân (rx, tx), full duplex.
- Dữ liệu 8 bit, tùy chọn parity chẵn/lẻ, 1 bit stop.
- FIFO RX 64 x 8 bit, FIFO TX 32 x 8 bit.
- Baud lập trình được; upstream ghi là đảm bảo tới 1 Mbps.
- Ngắt: tx_watermark, rx_watermark, tx_done, tx_empty, rx_overflow, rx_frame_err, rx_break_err, rx_timeout, rx_parity_err.
- Tương thích về tính năng với một cài đặt UART cụ thể trong Chromium EC (`chip/g/uart.c`), có thêm parity.

## Vị trí trong hệ thống gốc

Một IP ngoại vi trên bus TL-UL của chip Earl Grey, có chân rx/tx ra chip, một đầu ra `lsio_trigger` cho DMA và các ngắt nối PLIC. CPU Ibex ghi `WDATA`, đọc `RDATA`, cấu hình `CTRL`, `FIFO_CTRL`, `INTR_*`.

# Kiến trúc

## Block diagram

![UART của OpenTitan: khối thanh ghi, bộ tạo baud (NCO), FIFO TX/RX, bộ dịch nối tiếp, mạch kiểm lỗi và trạng thái (của upstream, hw/ip/uart/doc/block_diagram.svg)](diagrams/uart_block_diagram.png){width=95%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `uart` | `hw/ip/uart/rtl/uart.sv` | Top: bọc `uart_core` với bus TL-UL (`uart_reg_top`), cảnh báo |
| `uart_core` | `hw/ip/uart/rtl/uart_core.sv` | NCO, hai FIFO, bộ lọc, ngắt, timeout RX, loopback |
| `uart_tx` | `hw/ip/uart/rtl/uart_tx.sv` | Bộ dịch phát: start, 8 bit, parity tùy chọn, stop |
| `uart_rx` | `hw/ip/uart/rtl/uart_rx.sv` | Bộ dịch thu: bắt start, lấy mẫu giữa bit, kiểm stop/parity |
| `uart_reg_top`, `uart_reg_pkg` | `hw/ip/uart/rtl/` | Khối thanh ghi (regtool sinh từ `data/uart.hjson`) |

# Giao tiếp

## Cổng tín hiệu

Đã đối chiếu với `hw/ip/uart/doc/interfaces.md`.

| Tín hiệu | Hướng | Mô tả |
|---|---|---|
| `clk_i`, `rst_ni` | in | Clock chính, reset tích cực mức thấp |
| `tl_i`, `tl_o` | in/out | Bus TL-UL (thanh ghi) |
| `cio_rx_i` | in | Chân thu nối tiếp |
| `cio_tx_o`, `cio_tx_en_o` | out | Chân phát nối tiếp và cho phép |
| `lsio_trigger_o` | out | Kích DMA khi FIFO vượt ngưỡng watermark |
| `intr_*_o` | out | Chín ngắt (xem Tính năng) |
| `alert_*` | in/out | Cảnh báo `fatal_fault` khi lỗi toàn vẹn bus |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `TxFifoDepth`, `RxFifoDepth` | 32, 64 | Hằng trong `uart_reg_pkg.sv` (độ sâu FIFO, đều < 256) |

## Giao thức và timing

Khung nối tiếp: mức nghỉ 1; start (1 sang 0), 8 bit dữ liệu LSB trước, parity tùy chọn, stop (1). Mọi bit đều dài 16 chu kỳ x16.

# Mô tả chức năng

- **Baud (NCO):** công thức upstream `NCO = 16 · 2^N · f_baud / f_pclk`, với `N` là độ rộng trường (16 bit), rút gọn thành `NCO = 2^20 · f_baud / f_pclk`. Bộ cộng tích lũy tràn thì sinh một tick x16 (`nco_sum_q[16]` trong `uart_core.sv`). Với 50 MHz và 115200 baud, NCO = 2416 (làm tròn 2416,4).
- **Phát:** ghi `WDATA` đẩy byte vào FIFO TX; bộ phát lấy byte, dịch từng bit theo tick baud.
- **Thu:** lấy mẫu chân vào ở x16 sau bộ đồng bộ. Thấy mức thấp thì chờ 8 tick x16 (nửa bit) và kiểm lại; nếu đã lên lại thì bỏ qua (nhiễu hẹp). Sau đó lấy mẫu giữa mỗi bit và gom byte. Stop = 1 và parity đúng thì đẩy vào FIFO RX (64 byte), đọc ra qua `RDATA`.
- **Sai số baud:** upstream tính cửa sổ lấy mẫu stop là ±8 tick trên 144 (khoảng ±5,5%; ±5% nếu có parity); hai phía cùng lệch nên mỗi phía phải trong ±2,5%. Cần cẩn thận khi NCO nhỏ hơn 40.
- **Ngắt:** `tx_watermark`, `rx_watermark`, `tx_empty` là ngắt *mức* (trạng thái): giữ nguyên chừng nào điều kiện còn đúng, không xóa được bằng ghi `INTR_STATE`, và `tx_watermark`, `tx_empty` đang bật ngay sau reset. Các ngắt còn lại là *sự kiện*, dính tới khi ghi 1 để xóa.
- **Loopback:** `CTRL.SLPBK` (system loopback) và `CTRL.LLPBK` (line loopback) trong sơ đồ.

# Số liệu upstream công bố

- "Programmable baud rate guarantees to be met up to 1 Mbps" (`README.md`).
- Dung sai thu: ±8 trên 144 tick x16 (xấp xỉ ±5,5%), nên mỗi phía trong ±2,5% (`theory_of_operation.md`).
- Không công bố LE/Fmax/diện tích; không có số tổng hợp FPGA.

# Đo lại trong đồ án (cùng điều kiện)

Không áp dụng: đồ án không đối chiếu diện tích với UART của OpenTitan (khác bus, khác tính năng, khác FIFO; chưa có số upstream cùng điều kiện). Quy tắc 4 (số liệu cùng điều kiện) do đó không cho phép so LE/Fmax với bất kỳ số nào trong tài liệu upstream, và tài liệu này không so.

# So sánh với thiết kế của đồ án

| Tiêu chí | OpenTitan UART | Đồ án (`uart`, D49, D60..D62) |
|---|---|---|
| Bus | TL-UL | APB4 (`apb_pkg`), thanh ghi sinh bằng reggen |
| Khung | 8 bit, parity tùy chọn, 1 stop | 8N1 cố định, không parity |
| FIFO | TX 32, RX 64 | TX 16, RX 16 (`prim_fifo_sync`) |
| Baud | NCO 16 bit, `2^20·baud/f_clk` | Giống (reset 2416 = 115200 @ 50 MHz) |
| Lấy mẫu RX | x16, kiểm start sau 8 tick, mẫu giữa bit | Giống |
| Lọc nhiễu đầu vào | `CTRL.NF` tùy chọn | Không (chỉ lọc xung hẹp hơn nửa bit ở start) |
| Ngắt | 9 nguồn (có break, parity, timeout, tx_done) | 5 nguồn: tx_watermark, rx_watermark, tx_empty, rx_overflow, rx_frame_err |
| Break | Ngắt riêng `rx_break_err` | Một lần `rx_frame_err`, không sinh byte rác |
| Ngưỡng watermark | Lũy thừa 2 (`TXILVL`, `RXILVL` mã hóa) | Số byte trực tiếp 0..16 |
| Timeout RX | Có (`TIMEOUT_CTRL`) | Không |
| Loopback | System và line | Một loại: bộ thu nghe bộ phát, chân tx vẫn phát |
| DMA trigger, alert | `lsio_trigger`, `fatal_fault` | Không |
| Kiểm chứng | UVM + SVA + covergroup | cocotb với mô hình bit-level độc lập, mutation 100% |

# Kiểm chứng

Upstream có môi trường UVM (`hw/ip/uart/dv`) và testplan (`data/uart_testplan.hjson`) gồm các chuỗi như `uart_smoke`, `uart_rx_oversample`, `uart_rx_start_bit_filter`, `uart_noise_filter`, `uart_loopback`, `uart_fifo_overflow`, `uart_intr`, `uart_perf`. Đồ án không chạy UVM (không có simulator thương mại). Danh sách chuỗi này được dùng làm gợi ý cho các ca của TEST-UART trong `hw/ip/uart/doc/SPEC.md`.

# Nhận xét và bài học áp dụng

- **Học được:** công thức NCO và cách lấy mẫu x16 giữa bit; coi watermark/empty là sự kiện mức; kiểm lại start bit sau nửa bit để lọc nhiễu hẹp; tiêu chí dung sai baud ±2,5% mỗi phía.
- **Đồ án làm khác:** bỏ parity, break riêng, timeout, noise filter, DMA trigger để firmware bare-metal và test gọn; FIFO 16 byte để vừa M9K/logic nhỏ; ngưỡng watermark theo số byte để test và lập trình trực tiếp.
- **Không áp dụng:** TL-UL (D12), alert, bảo vệ toàn vẹn bus.

# Phụ lục: tái tạo nguồn

```bash
git clone --depth 1 --filter=blob:none --sparse https://github.com/lowRISC/opentitan.git src
cd src && git sparse-checkout set hw/ip/uart && git rev-parse HEAD   # 6a46099a5589717605c62a2a966fafc918a6bbf1
rsvg-convert -w 1400 hw/ip/uart/doc/block_diagram.svg -o uart_block_diagram.png
```
