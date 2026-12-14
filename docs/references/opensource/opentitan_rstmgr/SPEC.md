---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "OpenTitan rstmgr"
subtitle: "Bộ quản lý reset của OpenTitan Earl Grey: cây reset, nguyên nhân reset, reset mềm (chỉ tài liệu)"
doc_id: "REF-OTRSTMGR-001"
version: "1.0"
date: "2026-12-14"
status: "Đã review"
author:
  - "Phạm Chí Đạt"
ip_name: "rstmgr (hw/ip_templates/rstmgr, tài liệu)"
source_url: "https://github.com/lowRISC/opentitan"
commit: "6a46099a5589717605c62a2a966fafc918a6bbf1 (2026-12-14)"
clone_date: "2026-12-14 (sparse: chỉ tài liệu của hw/ip_templates/rstmgr)"
upstream_author: "lowRISC CIC, dự án OpenTitan (Google và các đối tác)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: hw/ip_templates/rstmgr/doc/reset_topology.svg (đổi sang PNG để dựng PDF)"
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu tham khảo cho IP sysctrl (D52, D69): tóm tắt khái niệm cây reset, nguyên nhân reset, reset mềm; so sánh với sysctrl"
---

# Giới thiệu

## Mục đích

`rstmgr` của OpenTitan là bộ quản lý reset của một SoC thật (đã tape-out) cùng họ với HMAC đã tham khảo (REF-OTHMAC-001). Tài liệu này tóm tắt các **khái niệm** mà `sysctrl` (BLK-SYSCTRL-001) học theo: gộp nhiều nguồn reset, ghi nhận nguyên nhân reset, reset mềm, kéo dài và nhả đồng bộ reset nguồn. Chỉ dùng để đối chiếu khái niệm và trích dẫn, không đưa vào `hw/ip/` (quy tắc 3).

## Phạm vi

Chỉ phần **tài liệu** (README, lý thuyết hoạt động, hướng dẫn lập trình, giao diện, sơ đồ cây reset) của mẫu IP `hw/ip_templates/rstmgr`. Không kéo về RTL, hjson thanh ghi, testbench hay mã sinh. Upstream tạo IP từ mẫu (`.tpl`) theo cấu hình chip, nên các file `.md.tpl` còn chứa chỉ thị mẫu; chỉ phần văn bản có giá trị tham khảo. Hai tài liệu thanh ghi (`registers.md.tpl`) và `interfaces.md.tpl` chỉ là khung sinh tự động, không có nội dung thanh ghi.

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| POR | Power-on reset, reset nguồn |
| `rst_por_n`, `rst_lc_n`, `rst_sys_n` | Cây reset gốc (nguồn), cây reset vòng đời (hầu hết logic), cây reset hệ thống (miền debug) |
| ndm reset | Non-debug-module reset: debugger yêu cầu reset mọi thứ trừ Debug Module |
| AON | Always-on, miền luôn cấp nguồn |
| `RESET_INFO` | Thanh ghi nguyên nhân reset của rstmgr |
| `sysctrl` | IP của đồ án (BLK-SYSCTRL-001) |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí trong thư mục này |
|---|---|---|
| [1] | README: tính năng | `hw/ip_templates/rstmgr/README.md.tpl` |
| [2] | Theory of operation: cây reset, reset nguyên nhân, reset mềm | `hw/ip_templates/rstmgr/doc/theory_of_operation.md.tpl` |
| [3] | Sơ đồ cây reset | `hw/ip_templates/rstmgr/doc/reset_topology.svg` |
| [4] | Programmers guide, checklist | `hw/ip_templates/rstmgr/doc/programmers_guide.md`, `checklist.md` |
| [5] | Tài liệu online | https://opentitan.org/book/hw/ip/rstmgr/index.html |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (`hw/ip_templates/rstmgr`) |
| Commit | `6a46099a5589717605c62a2a966fafc918a6bbf1` (2026-12-14) |
| Ngày lấy về | 2026-12-14, `git clone --depth 1 --filter=blob:none --sparse`, đã xóa `.git` lồng bên trong |
| Tác giả | lowRISC CIC, dự án OpenTitan |
| Giấy phép | Apache-2.0 (`LICENSE` trong thư mục này) |
| Sửa đổi cục bộ | Không có với file upstream. Thêm `diagrams/reset_topology.png` (đổi từ SVG bằng `rsvg-convert -w 1800`) để dựng PDF |
| Phần được giữ lại | `hw/ip_templates/rstmgr/README.md.tpl`, `doc/` (checklist, interfaces, programmers_guide, registers, theory_of_operation, `reset_topology.svg`); không có RTL |

> Mã tham khảo không được chép vào `rtl/` (quy tắc 3, CLAUDE.md). `rstmgr_por.sv` (bộ kéo dài POR) đã đọc để hiểu cơ chế nhưng không giữ lại.

# Tổng quan

## Tính năng

Theo README của upstream:

- Kéo dài (stretch) POR đầu vào.
- Reset hệ thống xếp tầng (POR → life cycle → hệ thống → module).
- Nhận yêu cầu reset từ ngoại vi (ví dụ aon_timer watchdog).
- Hỗ trợ reset non-debug-module của RISC-V (`ndmreset`).
- Reset mềm có giới hạn và có chọn lọc cho một số module.
- Thanh ghi thông tin nguyên nhân reset (`RESET_INFO`), crash dump alert và CPU.
- Kiểm tra nhất quán reset (reset consistency check) cho từng reset lá.
- Tách phần always-on và phần power-gated (README ghi chú: **chưa cài** trong RTL).

## Vị trí trong hệ thống gốc

IP ngoại vi trên bus TL-UL của Earl Grey, đi cùng `pwrmgr` (quản lý nguồn). Nguồn yêu cầu reset: ngoại vi (sysrst_ctrl, aon_timer), debug module `rv_dm`, power manager, alert handler, phần mềm.

# Kiến trúc

## Block diagram

![Cây reset của OpenTitan (của upstream, hw/ip_templates/rstmgr/doc/reset_topology.svg)](diagrams/reset_topology.png){width=95%}

## Các khối con

| Khối | Chức năng |
|---|---|
| POR stretcher (`rstmgr_por`) | Đồng bộ + lọc (3 tầng mặc định) + kéo dài (đếm 32 clock mặc định) `rst_por_n`; hoạt động trên clock AON chậm |
| Cây reset | `rst_por_n` → `rst_lc_n` (mọi logic trừ debug) → `rst_{module}_n`; `rst_por_n` → `rst_sys_n` (miền debug); mọi reset lá là bản đồng bộ với clock đích |
| Reset request logic | Gộp yêu cầu từ ngoại vi, `ndmreset_req`, power manager, alert handler, phần mềm |
| Thanh ghi | `RESET_INFO` (w1c, nhiều nguyên nhân), `ALERT_INFO`, `CPU_INFO`, `SW_RST_CTRL_N` (reset mềm từng module) |
| Reset consistency checker | Kiểm mỗi reset lá chỉ khi cha hoặc yêu cầu phần mềm đã assert |

# Giao tiếp

## Cổng tín hiệu

Upstream sinh cổng theo cấu hình chip nên không có danh sách cố định. Các nhóm chính (theo [2]): `por_n_i` (từ AST), yêu cầu reset ngoại vi, `ndmreset_req_i` (rv_dm), yêu cầu từ `pwrmgr`, nhóm reset lá `rst_*_no` theo từng clock/miền nguồn, bus TL-UL tới thanh ghi.

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `FilterStages` (`rstmgr_por`) | 3 | số tầng lọc/đồng bộ POR |
| `StretchCount` (`rstmgr_por`) | 32 | số clock AON giữ reset sau khi POR ổn định |

## Giao thức và timing

Upstream không công bố chu kỳ cụ thể của reset lá: độ dài và độ trễ đồng bộ phụ thuộc cấu hình clock, và tài liệu [2] chỉ định tính ("mỗi reset lá là bản đồng bộ của cây gốc"). Quy tắc quan trọng của upstream:

- Reset gốc POR **bất đồng bộ đặt, đồng bộ nhả**; bộ đếm chỉ chạy khi mọi tầng lọc bằng 1, về 0 nếu bất kỳ tầng nào thấp.
- Reset xếp tầng: khi cha assert thì mọi con assert.
- Nguyên nhân reset là w1c, phần mềm chịu trách nhiệm xóa nguyên nhân cũ.

# Mô tả chức năng

- **Nguyên nhân reset (`RESET_INFO`):** `POR` (khởi động nguội), `LOW_POWER_EXIT`, `NDM_RESET`, `SW_REQ`, `HW_REQ` (ngoại vi, có thể nhiều yêu cầu cùng lúc). Thanh ghi w1c. Bộ quản lý **liên tục ghi mọi nguyên nhân được phép**, nên một lần reset có thể mang nhiều bit. Riêng `POR`, việc ghi nhận bị chặn cho tới lần nhả reset đầu tiên của bộ xử lý.
- **Ndm reset:** ở trạng thái vòng đời sản xuất, `rst_sys_n` giống `rst_lc_n`; ở TEST/RMA/DEV, `ndmreset_req` chỉ reset phần còn lại, **giữ miền debug**, để debugger đặt breakpoint ngay sau reset.
- **Reset mềm:** chỉ cho vài module rất hạn chế (spi_device, spi_host, i2c, usbdev). Quy tắc: module có khóa cấu hình, xử lý bí mật, đổi cảm nhận thời gian/luồng điều khiển, cảm biến bảo mật hoặc vòng đời thì **không** được reset mềm. Reset mềm cho toàn hệ thống đi qua `pwrmgr` (`RESET_REQ`).
- **Reset consistency check:** mỗi reset lá phải do cha hoặc yêu cầu phần mềm; có timeout bằng độ trễ đồng bộ tối đa; vi phạm báo lỗi.
- **Không có reset HART chọn lọc** (`hartreset`): gây mâu thuẫn chính sách bảo mật vì phá tính chất xếp tầng.

# Số liệu upstream công bố

Không áp dụng: tài liệu của upstream không công bố diện tích, tần số hay số cycle cho `rstmgr`. Hai tham số mặc định của `rstmgr_por` (3 tầng lọc, 32 clock kéo dài) là giá trị cấu hình, không phải số đo.

# Đo lại trong đồ án (cùng điều kiện)

Không đo lại: `rstmgr` phụ thuộc `pwrmgr`, AST, TL-UL và bộ sinh mẫu của OpenTitan, không có khối nào tương ứng một-một để tổng hợp riêng trên EP4CE115F29C7. Số LE của `sysctrl` do đồ án tự tổng hợp (BLK-SYSCTRL-001, mục PPA); không đặt cạnh số của upstream (quy tắc 4, CLAUDE.md).

# So sánh với thiết kế của đồ án

| Tiêu chí | OpenTitan `rstmgr` | `sysctrl` của đồ án (D52, D69–D71) |
|---|---|---|
| Phạm vi | Cây reset nhiều miền (POR, lc, sys, module), nhiều clock, power domain | Một clock `clk_sys`, một cây reset `rst_sys_no` |
| Nguồn reset | Ngoại vi, ndm, pwrmgr, alert handler, phần mềm, POR | POR, `wdt_rst_i` (watchdog bite), `ndmreset_i` (SYSDBG), reset mềm |
| Nguyên nhân reset | `RESET_INFO` w1c, nhiều bit, POR chặn ghi cho tới nhả lần đầu | `RESET_CAUSE` w1c, nhiều bit; `por` = 1 từ reset nguồn (đặt bằng giá trị reset), ghi nhận cả khi đang giữ reset |
| Reset mềm | Chỉ vài module, qua pwrmgr cho toàn hệ thống | Toàn SoC, khóa 0xA5 vào `SOFT_RESET` |
| Giữ debug qua ndm reset | Có (`rst_sys_n` khác `rst_lc_n` ở trạng thái DEV) | Không tách cây trong `sysctrl`: `rst_sys_no` là một reset chung; SoC spec §8.1 ghi `ndmreset` reset toàn SoC trừ miền debug, nên SYSDBG phải không dùng `rst_sys_no` cho miền debug (việc nối do bước ghép SoC) |
| Kéo dài POR | Lọc 3 tầng + đếm 32 clock AON | Bộ đếm `ResetCycles` (16) + 2 FF đồng bộ nhả; POR nhả đồng bộ do chip top (D70) |
| Kiểm nhất quán reset lá | Có | Không có (một cây, không có reset lá riêng) |
| Thanh ghi nháp sống qua reset | Crash dump `ALERT_INFO`, `CPU_INFO` | `SCRATCH0/1` thuộc miền `rst_por_ni` |
| Bus | TL-UL | APB4 (D33), reggen |

# Kiểm chứng

Không có testbench chạy trên mã upstream trong đồ án (chỉ kéo tài liệu). Hành vi của `sysctrl` được kiểm bằng mô hình Python độc lập theo cycle và mutation test (BLK-SYSCTRL-001, mục Đặc tả kiểm chứng); không có chuẩn chính thức cho bộ điều khiển reset nên không có vector chính thức.

# Nhận xét và bài học áp dụng

- **Học được:**
  - ghi nhận **mọi** nguyên nhân reset (nhiều bit) thay vì chỉ nguyên nhân cuối; thanh ghi nguyên nhân là w1c và firmware chịu trách nhiệm xóa;
  - POR là reset gốc bất đồng bộ đặt, đồng bộ nhả; kéo dài POR bằng bộ đếm; reset con xếp tầng;
  - `ndmreset` là một nguyên nhân riêng, tách khỏi reset phần cứng thông thường;
  - hạn chế reset mềm: module có khóa/bí mật không được tự reset.
- **Đồ án làm khác:** một miền reset và một clock (D27) nên không cần reset lá, kiểm nhất quán hay tách AON/Main; reset mềm cho toàn SoC theo khóa 0xA5 (D52, D71) vì firmware bare-metal cần cách tự khởi động lại.
- **Không áp dụng:** `pwrmgr`, low power exit, alert/CPU crash dump, shadow reset, TL-UL (D12).

# Phụ lục: tái tạo kết quả

```bash
git clone --depth 1 --filter=blob:none --sparse https://github.com/lowRISC/opentitan.git opentitan_rstmgr
cd opentitan_rstmgr && git checkout 6a46099a5589717605c62a2a966fafc918a6bbf1
git sparse-checkout set --no-cone /hw/ip_templates/rstmgr/README.md.tpl /hw/ip_templates/rstmgr/doc/ /LICENSE
rsvg-convert -w 1800 hw/ip_templates/rstmgr/doc/reset_topology.svg -o diagrams/reset_topology.png
```
