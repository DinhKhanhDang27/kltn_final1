---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "OpenTitan AON Timer"
subtitle: "Timer đánh thức 64 bit và watchdog bark/bite 32 bit của OpenTitan Earl Grey, bus TL-UL"
doc_id: "REF-OTAON-001"
version: "1.0"
date: "2026-12-14"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "aon_timer (hw/ip/aon_timer)"
source_url: "https://github.com/lowRISC/opentitan"
commit: "6a46099a5589717605c62a2a966fafc918a6bbf1 (2026-12-14)"
clone_date: "2026-12-14 (shallow + sparse: chỉ hw/ip/aon_timer, bỏ thư mục dv)"
upstream_author: "lowRISC CIC, dự án OpenTitan (Google và các đối tác)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: hw/ip/aon_timer/doc/aon_timer_block_diagram.svg (chuyển PNG để vào PDF)"
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu: tóm tắt đặc tả, đối chiếu RTL với README upstream, so sánh với IP timer của đồ án (D51, D66-D68)"
---

# Giới thiệu

## Mục đích

`aon_timer` của OpenTitan là mẫu tham khảo cho khối watchdog bark rồi bite của IP `timer` (D51): hai ngưỡng, ngắt bark, yêu cầu reset bite tới bộ quản lý reset, dừng đếm khi ngủ. Tài liệu này ghi lại hành vi thật của upstream (đã đối chiếu RTL) và chỉ ra chỗ đồ án làm khác và vì sao. Chỉ để đối chiếu, không đưa mã vào `hw/ip/` (CLAUDE.md quy tắc 3).

## Phạm vi

Gồm lõi đếm (`aon_timer_core.sv`), top (`aon_timer.sv`), tài liệu `README.md` và `doc/*`. Không gồm khối thanh ghi sinh tự động, đồng bộ miền clock AON, RACL, alert, cơ chế leo thang vòng đời chip.

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| AON | Always-On: miền clock chậm (~200 kHz) luôn chạy |
| WKUP | Timer đánh thức 64 bit |
| WDOG | Watchdog 32 bit |
| bark / bite | Ngưỡng cảnh báo (ngắt) / ngưỡng reset |
| pet | Nạp lại bộ đếm để watchdog không hết giờ |
| TL-UL | TileLink Uncached Lightweight (bus của OpenTitan) |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí trong dự án |
|---|---|---|
| [1] | README (tổng quan, WKUP, WDOG, bark, bite) | `hw/ip/aon_timer/README.md` |
| [2] | Theory of operation, programmer's guide | `hw/ip/aon_timer/doc/theory_of_operation.md`, `programmers_guide.md` |
| [3] | Thanh ghi, giao tiếp | `hw/ip/aon_timer/doc/registers.md`, `interfaces.md` |
| [4] | RTL lõi | `hw/ip/aon_timer/rtl/aon_timer_core.sv`, `aon_timer.sv` |
| [5] | Tài liệu online | https://opentitan.org/book/hw/ip/aon_timer/index.html |

Không có chuẩn chính thức (ISO/IEEE/NIST) cho timer và watchdog; tài liệu này là tham chiếu thiết kế, không phải chuẩn. Kiểm chứng IP của đồ án dùng mô hình Python độc lập (xem SPEC của `timer`).

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (`hw/ip/aon_timer`) |
| Commit | `6a46099a5589717605c62a2a966fafc918a6bbf1` (2026-12-14) |
| Ngày lấy về | 2026-12-14, `git clone --depth 1 --filter=blob:none --sparse`, đã xóa `.git`, bỏ `dv/` |
| Tác giả | lowRISC CIC, dự án OpenTitan |
| Giấy phép | Apache-2.0 |
| Trạng thái upstream | Đã tape-out trong Earl Grey 1.0.0; IP phiên bản 2.1.0, mức D3/V3 (theo README) |
| Sửa đổi cục bộ | Không có |

# Tổng quan

## Tính năng

Theo README của upstream:

- Hai timer đếm lên: WKUP 64 bit (có bộ chia 12 bit) và WDOG 32 bit (không có bộ chia).
- Mỗi timer có ngưỡng; chạm ngưỡng thì đặt ngắt mức ở miền SYS và yêu cầu đánh thức ở miền AON.
- Watchdog có hai ngưỡng: bark (ngắt, đánh thức) và bite (yêu cầu reset tới power manager).
- Watchdog dừng khi `sleep_mode_i` nếu `pause_in_sleep` = 1; cả hai timer dừng khi `lc_escalate_en_i` bật.
- `WDOG_REGWEN` (rw0c): xóa một lần thì cấu hình watchdog bị khóa tới reset.

## Vị trí trong hệ thống gốc

Ngoại vi trên bus TL-UL của Earl Grey, chạy ở miền clock AON; ngắt đi tới PLIC, `aon_timer_rst_req_o` đi tới power manager để reset hệ thống.

# Kiến trúc

## Block diagram

![AON Timer: ngắt về PLIC, wkup_req và rst_req về power manager/reset manager (của upstream, hw/ip/aon_timer/doc/aon_timer_block_diagram.svg)](diagrams/aon_timer_block_diagram.png){width=90%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `aon_timer` | `rtl/aon_timer.sv` | Top: khối thanh ghi, đồng bộ miền clock, ngắt, alert |
| `aon_timer_core` | `rtl/aon_timer_core.sv` | Bộ chia, bộ đếm WKUP, điều kiện bark/bite |
| `aon_timer_reg_top` | `rtl/aon_timer_reg_top.sv` | Thanh ghi TL-UL (sinh tự động) |

# Giao tiếp

## Cổng tín hiệu

Đã đối chiếu với `rtl/aon_timer.sv`.

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk_i`, `rst_ni` | in | 1 | Clock/reset miền hệ thống (bus) |
| `clk_aon_i`, `rst_aon_ni` | in | 1 | Clock/reset miền AON (bộ đếm) |
| `tl_i`, `tl_o` | in/out | struct | Bus TL-UL |
| `lc_escalate_en_i` | in | `lc_tx_t` | Leo thang vòng đời: dừng cả hai timer |
| `sleep_mode_i` | in | 1 | Chế độ ngủ: dừng watchdog nếu `pause_in_sleep` |
| `intr_wkup_timer_expired_o`, `intr_wdog_timer_bark_o` | out | 1 | Ngắt mức tới PLIC |
| `nmi_wdog_timer_bark_o` | out | 1 | Bản sao của ngắt bark (nối NMI) |
| `wkup_req_o` | out | 1 | Yêu cầu đánh thức, giữ tới khi ghi 0 vào `WKUP_CAUSE` |
| `aon_timer_rst_req_o` | out | 1 | Yêu cầu reset khi bite |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `EnableRacl` | 0 | Bật kiểm soát truy cập RACL |
| `AlertAsyncOn`, `AlertSkewCycles` | 1, 1 | Cấu hình alert |

## Giao thức và timing

Bộ đếm chạy ở miền AON; đọc/ghi thanh ghi đi qua bộ đồng bộ nên ghi có thể hoàn tất trước khi tới thanh ghi thật (upstream khuyên đọc lại để chắc chắn). Phần này của upstream **không** áp dụng cho đồ án (một clock `clk_sys`).

# Mô tả chức năng

Đối chiếu README với `aon_timer_core.sv`:

- **Watchdog đếm:** `wdog_incr = enable & ~lc_escalate & ~(sleep_mode & pause_in_sleep)`. Mỗi cycle `wdog_incr` thì `WDOG_COUNT` cộng 1 (ghi qua cổng `wdog_count_reg_wr`).
- **Bark:** `wdog_intr_o = wdog_incr & (count >= bark_thold)`. Điều kiện là mức theo từng tick: **bark bắn lại ở mọi tick** khi count còn >= ngưỡng; ngắt được giữ lại bằng `INTR_STATE`, và phần mềm phải pet để dừng.
- **Bite:** `wdog_reset_req_o = wdog_incr & (count >= bite_thold)`, cũng là mức theo từng tick; đi tới power manager để reset.
- **Pet:** ghi 0 vào `WDOG_COUNT` (không có giá trị magic).
- **Cấu hình không hợp lệ:** upstream không kiểm. Giá trị reset của cả hai ngưỡng là 0, nên bật watchdog khi chưa cấu hình thì bark và bite ngay ở tick đầu.
- **Khóa:** `WDOG_REGWEN.regwen` kiểu rw0c khóa mọi thanh ghi cấu hình watchdog (kể cả ngưỡng) tới reset.
- **WKUP:** `wkup_incr` khi `prescale_count == prescaler`; ngắt khi `wkup_incr & count >= thold`; cần xóa bộ đếm, nếu không ngắt bắn lại ở lần chia tiếp theo.

# Số liệu upstream công bố

Upstream không công bố số LE, Fmax hay công suất cho IP này trong README. Chỉ có thông tin tần số vận hành (~200 kHz) và thời gian đếm tối đa (khoảng 6 giờ cho watchdog, gần 3 triệu năm cho WKUP).

# Đo lại trong đồ án (cùng điều kiện)

Không áp dụng: tài liệu này dùng để so sánh hành vi và giao diện, không so diện tích hay tốc độ. Số tổng hợp của IP `timer` của đồ án (nếu có) nằm ở `results/syn_fpga/`; không đặt cạnh số của upstream vì khác miền clock, khác bus, khác chip.

# So sánh với thiết kế của đồ án

| Tiêu chí | OpenTitan `aon_timer` | IP `timer` của đồ án (D51, D66-D68) |
|---|---|---|
| Bus | TL-UL | APB4 |
| Clock | Hai miền: `clk_i` và `clk_aon_i` (~200 kHz) | Một miền `clk_sys` 50 MHz (D27) |
| Timer đa dụng | WKUP 64 bit, bộ chia 12 bit | Hai timer 32 bit, chung bộ chia `PRESCALE` 16 bit, one-shot/chu kỳ |
| Watchdog | 32 bit, không có bộ chia (đếm mỗi clock AON) | 32 bit, đếm theo tick của `PRESCALE` chung |
| Ngưỡng | bark, bite, reset = 0 | bark, bite, reset = `0x7FFF_FFFF` / `0xFFFF_FFFF` (không bite ngay khi bật) |
| Cấu hình sai | Không kiểm | `BARK = 0` hoặc `BARK >= BITE`: không chạy, cờ `cfg_err` (D67) |
| Điều kiện bark/bite | Mức theo từng tick khi count >= ngưỡng | Sự kiện một lần mỗi chu kỳ pet (bark); mức giữ tới reset (bite) (D66) |
| Pet | Ghi 0 vào `WDOG_COUNT` | Ghi magic `0x5045_5421` vào `WDT_PET`; sai magic thì đếm và báo (D68) |
| Khóa | `WDOG_REGWEN` khóa mọi cấu hình | `lock` khóa trạng thái bật; BARK/BITE vẫn ghi được (giới hạn của reggen, ghi ở SPEC) |
| Dừng khi ngủ/debug | `sleep_mode_i` + bit `pause_in_sleep` | `wdt_pause_i` (debug mode của Ibex, D47), dừng không điều kiện |
| Đầu ra reset | `aon_timer_rst_req_o`, từng tick | `wdt_rst_o`, mức giữ tới reset hệ thống, nối SYSCTRL (D52) |
| Ngắt | hai ngắt riêng + NMI | một ngắt gộp `irq_o` (PLIC 3) với `INTR_STATE` w1c / `INTR_ENABLE` |
| Bảo mật bus | Alert, RACL, toàn vẹn bus | Không có |

# Kiểm chứng

Upstream có môi trường DV (UVM) trong `hw/ip/aon_timer/dv`; thư mục này không được lấy về. Đồ án không chạy lại bộ DV của upstream; IP `timer` có testbench cocotb và mô hình Python riêng (SPEC của `timer`).

# Nhận xét và bài học áp dụng

- **Học được:**
  - tách "bark" (ngắt, còn cứu được) khỏi "bite" (reset);
  - khóa cấu hình tới reset để firmware lỗi không tắt được watchdog;
  - dừng watchdog khi hệ thống ở trạng thái đặc biệt (ngủ; ở đồ án là debug).
- **Đồ án làm khác:**
  - giá trị reset an toàn cho ngưỡng và kiểm tính hợp lệ `BARK < BITE`, vì mặc định 0 của upstream làm bite ngay khi bật;
  - magic cho pet, tránh pet nhầm do con trỏ lạc ghi 0;
  - bite là mức giữ tới reset thay vì bắn lại mỗi tick, đơn giản hóa SYSCTRL (chỉ cần chốt nguyên nhân một lần).
- **Không áp dụng:** miền clock AON, đồng bộ liên miền, RACL, alert, `lc_escalate_en`, timer 64 bit.

# Phụ lục: tái tạo kết quả

```bash
git clone --depth 1 --filter=blob:none --sparse https://github.com/lowRISC/opentitan.git
cd opentitan && git sparse-checkout set hw/ip/aon_timer
git checkout 6a46099a5589717605c62a2a966fafc918a6bbf1   # hoặc dùng commit đã ghi ở trên
```
