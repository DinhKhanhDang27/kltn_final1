---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "OpenTitan GPIO"
subtitle: "GPIO 32 chân của OpenTitan (ip_template), ngắt theo sườn/mức, lọc nhiễu, ghi đầu ra trực tiếp hoặc có mặt nạ"
doc_id: "REF-OTGPIO-001"
version: "1.0"
date: "2026-12-14"
status: "Đã review"
author:
  - "Phạm Chí Đạt"
ip_name: "gpio (hw/ip_templates/gpio), prim_filter_ctr (hw/ip/prim/rtl/prim_filter_ctr.sv)"
source_url: "https://github.com/lowRISC/opentitan"
commit: "6a46099a5589717605c62a2a966fafc918a6bbf1 (2026-12-14)"
clone_date: "2026-12-14 (shallow + sparse: chỉ hw/ip_templates/gpio không có dv/, prim_filter_ctr.sv, LICENSE)"
upstream_author: "lowRISC CIC, dự án OpenTitan (Google và các đối tác)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: hw/ip_templates/gpio/doc/gpio_blockdiagram.svg (kèm bản PNG dựng lại từ SVG để chèn vào PDF)"
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template chuẩn (D21) cho đợt ngoại vi (D50, D63): tóm tắt kiến trúc, so sánh với gpio của đồ án"
---

# Giới thiệu

## Mục đích

GPIO của OpenTitan là mẫu tham khảo cho khối `gpio` của đồ án (D50): cũng là APB/TL-UL slave 32 chân, ngắt theo sườn, lọc nhiễu nút bấm. Tài liệu này ghi lại kiến trúc upstream để so sánh và để giải thích những chỗ đồ án làm khác (SET/CLR/TGL thay cho ghi có mặt nạ, ngưỡng lọc là thanh ghi). Chỉ dùng để đối chiếu, không đưa vào `hw/ip/` (quy tắc 3).

## Phạm vi

Gồm RTL template `gpio.sv.tpl`, mô tả thanh ghi `gpio.hjson.tpl`, tài liệu `theory_of_operation.md.tpl` và `prim_filter_ctr`. Không gồm phần DV của upstream, các biến thể `per_pin_view`, bộ đếm chu kỳ đầu vào (`num_inp_period_counters`), lấy mẫu strap phần cứng, RACL. Upstream chỉ có số liệu mô tả, không có số liệu tổng hợp công bố, nên tài liệu này không có mục đo lại.

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| TL-UL | TileLink Uncached Lightweight (bus của OpenTitan) |
| hwext | Thanh ghi mà trường nằm ngoài khối thanh ghi sinh tự động, do phần cứng tự quản lý |
| w1c | Ghi 1 để xóa |
| qe | Xung báo thanh ghi vừa được ghi |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí trong dự án |
|---|---|---|
| [1] | README (tính năng, tham số) | `hw/ip_templates/gpio/README.md.tpl` |
| [2] | Theory of operation (đầu ra, đầu vào, ngắt) | `hw/ip_templates/gpio/doc/theory_of_operation.md.tpl` |
| [3] | Mô tả thanh ghi (hjson) | `hw/ip_templates/gpio/data/gpio.hjson.tpl` |
| [4] | RTL | `hw/ip_templates/gpio/rtl/gpio.sv.tpl`, `hw/ip/prim/rtl/prim_filter_ctr.sv` |
| [5] | AMBA APB Protocol Spec IHI0024E (bus của đồ án) | `docs/references/specs/` |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (`hw/ip_templates/gpio`, `hw/ip/prim/rtl/prim_filter_ctr.sv`) |
| Commit | `6a46099a5589717605c62a2a966fafc918a6bbf1` (2026-12-14) |
| Ngày lấy về | 2026-12-14, clone nông + sparse, đã xóa `.git` lồng bên trong |
| Tác giả | lowRISC CIC, dự án OpenTitan |
| Giấy phép | Apache-2.0 (file `LICENSE`) |
| Sửa đổi cục bộ | Không có |
| Phần được giữ lại | Thư mục `hw/ip_templates/gpio` trừ `dv/`; `prim_filter_ctr.sv`. Trong bản này GPIO nằm ở `ip_templates` (Mako template), không phải `hw/ip/gpio`; file `.tpl` không biên dịch trực tiếp |

> Mã tham khảo không được chép vào `rtl/` (quy tắc 3, CLAUDE.md). Muốn dùng phải có quyết định trong `notes/decisions.md` và đặt trong `vendor/`.

# Tổng quan

## Tính năng

Theo `README.md.tpl` của upstream:

- 32 cổng GPIO.
- Ngắt theo từng chân: sườn lên, sườn xuống, mức cao, mức thấp (bốn thanh ghi `INTR_CTRL_EN_*`).
- Hai cách ghi đầu ra: ghi trực tiếp (`DIRECT_OUT`) và ghi có mặt nạ an toàn luồng (`MASKED_OUT_LOWER/UPPER`: 16 bit dữ liệu + 16 bit mặt nạ, không cần đọc-sửa-ghi).
- Thanh ghi cho phép đầu ra `DATA_OE` (cổng ba trạng thái ở pad) cùng ba cách ghi như trên.
- Lọc nhiễu bật theo từng chân (`CTRL_EN_INPUT_FILTER`), ngưỡng cố định 16 cycle (CntWidth = 4).
- Tùy chọn: đồng bộ hai tầng ở đầu vào (`GpioAsyncOn`), strap phần cứng sau reset, bộ đếm chu kỳ đầu vào, khung nhìn theo chân (`per_pin_view`), RACL.

## Vị trí trong hệ thống gốc

IP ngoại vi trên bus TL-UL của chip Earl Grey (cùng CPU Ibex). Nối với pad qua khối pinmux; cổng `cio_gpio_i/o`, `cio_gpio_en_o`, ngắt `intr_gpio_o[31:0]` (32 ngắt riêng, mỗi chân một ngắt).

# Kiến trúc

## Block diagram

![GPIO: thanh ghi DATA_OUT/DATA_OE do phần cứng quản lý ngoài khối thanh ghi, nối pad (của upstream, hw/ip_templates/gpio/doc/gpio_blockdiagram.svg)](diagrams/gpio_blockdiagram.png){width=85%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `gpio` | `hw/ip_templates/gpio/rtl/gpio.sv.tpl` | Top: khối thanh ghi, `DATA_OUT`/`DATA_OE` (hwext), phát hiện sườn/mức, ngắt |
| `prim_filter_ctr` | `hw/ip/prim/rtl/prim_filter_ctr.sv` | Một chân: đồng bộ 2 FF tùy chọn, bộ đếm lọc, giá trị lưu |
| `prim_flop_2sync` | `hw/ip/prim/rtl/` (không lấy về) | Đồng bộ hai tầng cho `GpioAsyncOn` |
| `prim_intr_hw` | `hw/ip/prim/rtl/` (không lấy về) | Trạng thái ngắt `INTR_STATE`, mặt nạ `INTR_ENABLE`, ngõ ra |

# Giao tiếp

## Cổng tín hiệu

Đã đối chiếu với `gpio.sv.tpl` và `gpio.hjson.tpl`.

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk_i`, `rst_ni` | in | 1 | Clock, reset tích cực mức thấp |
| `tl_i`, `tl_o` | in/out | struct | Bus TL-UL |
| `cio_gpio_i` | in | `NumIOs` | Giá trị chân vào |
| `cio_gpio_o`, `cio_gpio_en_o` | out | `NumIOs` | Giá trị chân ra và cho phép đầu ra |
| `intr_gpio_o` | out | `NumIOs` | Một ngắt mức cho mỗi chân |
| `strap_en_i`, `sampled_straps_o` | in/out | 1, 32 | Chỉ khi `GpioAsHwStrapsEn = 1` |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `NumIOs` | 32 | Số chân |
| `GpioAsyncOn` | 1 | Thêm đồng bộ 2 FF ở đầu vào |
| `GpioAsHwStrapsEn` | 0 (Earl Grey) | Lấy mẫu strap sau reset |
| `per_pin_view`, `num_inp_period_counters` | true / 0 (Earl Grey) | Tham số template (ipgen) |

## Giao thức và timing

Bus TL-UL. `DATA_IN` luôn đọc được. Theo tài liệu upstream: hai flop đồng bộ ở đầu vào cộng thêm độ trễ định tuyến; độ trễ có thể lệch tới một cycle tùy pha của chân so với clock. Bộ lọc là bộ đếm: giá trị mới phải khác giá trị đã lưu liên tiếp đủ ngưỡng thì mới được chấp nhận (`prim_filter_ctr`: "new input must be opposite value from stored value for #Cycles before switching to new value"). Khi lọc tắt thì đầu ra bằng đầu vào sau đồng bộ.

# Mô tả chức năng

- **Đầu ra:** một thanh ghi 32 bit `DATA_OUT` do phần cứng giữ (hwext), có hai đường ghi: `DIRECT_OUT` (toàn bộ) và `MASKED_OUT_LOWER/UPPER` (dữ liệu 16 bit + mặt nạ 16 bit, chỉ bit có mặt nạ 1 được đổi). Đọc `MASKED_OUT_*` trả về 16 bit dữ liệu tương ứng, nửa mặt nạ đọc ra 0. Đọc `DIRECT_OUT` trả về cả 32 bit.
- **Đầu vào:** `DATA_IN` là giá trị sau lọc (nếu bật). Mỗi chân qua một `prim_filter_ctr`.
- **Phát hiện sườn:** `data_in_q <= data_in_d`; `event_rise = data_in_d & ~data_in_q`; `event_fall = ~data_in_d & data_in_q` (đã đọc trong `gpio.sv.tpl`). Sự kiện được AND với mặt nạ `INTR_CTRL_EN_RISING/FALLING` rồi đưa vào `prim_intr_hw`; mức cao/thấp lấy trực tiếp từ `data_in_d`.
- **Ngắt:** `INTR_STATE` (w1c, mỗi chân một bit), `INTR_ENABLE`, `INTR_TEST`; ngắt là mức. Mỗi chân có đường ngắt riêng tới PLIC.
- **Tương quan:** cấu hình sườn lên và xuống cùng lúc được phép, nhưng phần cứng không cho biết sườn nào gây ngắt (theo tài liệu upstream).

# Số liệu upstream công bố

Không áp dụng: upstream không công bố diện tích hay Fmax của GPIO. Phần thông số duy nhất là số cycle lọc (16) trong tài liệu.

> Chỉ dùng để tham khảo. Không so sánh trực tiếp với số đo của đồ án vì khác chip, tool hoặc ràng buộc (quy tắc 4, CLAUDE.md).

# Đo lại trong đồ án (cùng điều kiện)

Không đo `gpio` của OpenTitan: nó phụ thuộc `prim_intr_hw`, `prim_flop_2sync`, `tlul_*` mà đồ án không lấy về, và nối bus TL-UL khác APB. Số LE/Fmax của `gpio` đồ án do phiên tổng hợp chung đo (`results/syn_fpga/`), không so với upstream.

# So sánh với thiết kế của đồ án

| Tiêu chí | OpenTitan GPIO | `gpio` của đồ án (D50, D63) |
|---|---|---|
| Bus | TL-UL | APB4 (`apb_pkg`), thanh ghi sinh bằng reggen (D25, D33) |
| Chân | 32 vào/ra chung một cổng, thêm `DATA_OE` ba trạng thái | 32 ra (`gpio_out_o`) và 32 vào (`gpio_in_i`) tách riêng, không hai chiều; tham số `NumOut`, `NumIn` |
| Ghi đầu ra | `DIRECT_OUT` + ghi có mặt nạ 16 bit (dữ liệu và mặt nạ trong cùng một word) | `DATA_OUT` + `OUT_SET`/`OUT_CLR`/`OUT_TGL`, mỗi thanh ghi 32 bit mặt nạ (đặt/xóa/đảo nguyên tử, không cần chia nửa) |
| Đọc lại đầu ra | `DIRECT_OUT` đọc/ghi cùng địa chỉ (hwext) | `DATA_OUT` ghi, `DATA_OUT_RB` đọc: reggen chưa có trường rw do phần cứng sửa (D63) |
| Ngắt | 4 loại: sườn lên, sườn xuống, mức cao, mức thấp; 32 ngắt riêng | Sườn lên, sườn xuống; một ngắt mức gộp `irq_o = OR(INTR_STATUS AND INTR_EN)` tới PLIC nguồn 2 |
| Lọc nhiễu | Bật theo chân; ngưỡng cố định 16 cycle | Bật theo chân (`FILTER_EN`); ngưỡng `FILTER_CYCLES` 20 bit cấu hình được |
| Đồng bộ đầu vào | Tùy chọn `GpioAsyncOn` | Luôn 2 FF |
| Sự kiện trùng lệnh xóa | `prim_intr_hw` (không lấy về, không kiểm) | Sự kiện thắng lệnh xóa (reggen w1c), có test riêng |
| Tính năng khác | strap, bộ đếm chu kỳ, khung nhìn theo chân, RACL | Không làm |
| Kiểm chứng | UVM theo testplan | cocotb + mô hình Python theo cycle + mutation 21 mutant |

# Kiểm chứng

Không chạy mã của upstream (không có mô phỏng ở đây). Nội dung các mục trên được đọc trực tiếp từ `gpio.sv.tpl`, `prim_filter_ctr.sv`, `gpio.hjson.tpl` và `theory_of_operation.md.tpl` trong thư mục `hw/` của tài liệu này. Số cycle lọc "16" lấy từ tài liệu upstream (`theory_of_operation.md.tpl`), phù hợp với `CntWidth = 4` và `thresh_i` toàn 1 trong `gpio.sv.tpl`; đồ án không phụ thuộc vào giá trị này.

# Nhận xét và bài học áp dụng

- **Học được:** ghi đầu ra nguyên tử không cần đọc-sửa-ghi (đồ án chọn SET/CLR/TGL, gọn hơn mặt nạ 16+16); phát hiện sườn bằng một thanh ghi trễ trên giá trị đã lọc; lọc bằng bộ đếm theo chân (rẻ hơn lọc bằng thanh ghi dịch khi ngưỡng lớn).
- **Đồ án làm khác:** ngưỡng lọc cấu hình được (nút KEY cần vài mili giây, tức vài trăm nghìn cycle ở 50 MHz, không thể cố định 16 cycle); một ngắt gộp thay vì 32 ngắt (PLIC của đồ án có 10 nguồn, spec §4); đầu vào và đầu ra tách riêng vì board DE2-115 không cần chân hai chiều.
- **Không áp dụng:** `DATA_OE` (D50 loại chân hai chiều), ngắt theo mức, strap, bộ đếm chu kỳ, `per_pin_view`.
