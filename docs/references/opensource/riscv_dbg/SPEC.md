---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã vendor"
title: "pulp-platform/riscv-dbg"
subtitle: "Debug Module RISC-V (Debug Spec 0.13.2) kiểu execution-based, DMI, SBA, DTM JTAG; vendor cùng common_cells"
doc_id: "VND-RISCVDBG-001"
version: "1.0"
date: "2026-12-14"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "dm_top (hw/vendor/riscv_dbg/riscv_dbg/src/dm_top.sv)"
source_url: "https://github.com/pulp-platform/riscv-dbg"
commit: "643607e19df3435cfd77cc56143e2637f5900a6e (2026-09-15, nhánh master, sau v0.10.1); common_cells 1281545696eb3fcba50ec5b4275993476a3c710e (v1.40.0, 2026-07-02)"
clone_date: "2026-12-14 (tải tarball tại commit cố định, không có .git; chỉ giữ phần dm_top cần)"
upstream_author: "ETH Zurich và Đại học Bologna (PULP Platform); tác giả chính Florian Zaruba, Robert Balas, Andreas Traber"
license: "Solderpad Hardware License 0.51 (riscv-dbg, common_cells/fifo_v3); assertions.svh: Apache-2.0 (lowRISC)"
diagram_origin: "Của upstream: doc/debugsys_schematic.svg, doc/dmi_protocol.svg"
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu khi vendor riscv-dbg cho khối SYSDBG (D53, D72)"
---

# Giới thiệu

## Mục đích

`riscv-dbg` cung cấp **Debug Module (DM)** tuân theo RISC-V External Debug Support 0.13.2, đã chạy trong CVA6, CV32E40P và Ibex. SYSDBG của đồ án (D47, D53) dùng nguyên DM này, còn DTM thì tự viết (`sysdbg_dtm`, mục "So sánh"). Tài liệu ghi nguồn gốc, phạm vi vendor, giao tiếp và những điểm cần biết khi tích hợp với Ibex.

## Phạm vi

Vendor: `dm_top` và các khối con (`dm_csrs`, `dm_mem`, `dm_sba`, debug ROM, `dm_pkg`), cùng `fifo_v3` của `common_cells` (duy nhất phụ thuộc của DM). **Không dùng** `dmi_jtag`, `dmi_jtag_tap`, `dmi_cdc` (được thay bằng `sysdbg_dtm`, D53) nhưng vẫn giữ nguyên trong thư mục vendor.

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| DM / DTM | Debug Module / Debug Transport Module |
| DMI | Debug Module Interface: bus thanh ghi giữa DTM và DM (địa chỉ 7 bit, dữ liệu 32 bit) |
| SBA | System Bus Access: DM tự đọc/ghi bus hệ thống |
| hart | luồng thực thi phần cứng (ở đây là lõi Ibex) |
| ndmreset | reset phần còn lại của hệ thống, không reset DM |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí |
|---|---|---|
| [1] | RISC-V External Debug Support 0.13.2 | `docs/references/specs/riscv-debug-spec-0.13.2.pdf` |
| [2] | Tài liệu hệ thống debug của upstream | `hw/vendor/riscv_dbg/riscv_dbg/doc/debug-system.md` |
| [3] | README, CHANGELOG của upstream | `hw/vendor/riscv_dbg/riscv_dbg/README.md`, `CHANGELOG.md` |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/pulp-platform/riscv-dbg ; https://github.com/pulp-platform/common_cells |
| Commit | riscv-dbg `643607e19df3435cfd77cc56143e2637f5900a6e` (2026-09-15, "Merge pull request #206 ... fix-cmderr-compliance"); common_cells `1281545696eb3fcba50ec5b4275993476a3c710e` (v1.40.0) |
| Ngày lấy về | 2026-12-14, tarball từ `codeload.github.com` tại đúng hai commit trên (không có `.git`) |
| Tác giả | ETH Zurich, Đại học Bologna (PULP Platform) |
| Giấy phép | Solderpad Hardware License 0.51 (SPDX `SHL-0.51`): `hw/vendor/riscv_dbg/riscv_dbg/LICENSE`, `LICENSE.SiFive` (phần mã gốc SiFive), `hw/vendor/riscv_dbg/common_cells/LICENSE`. `assertions.svh` đầu file ghi Apache-2.0 (lowRISC) |
| Sửa đổi cục bộ | Không có (mã giữ nguyên). Tích hợp làm ở `sysdbg.sv` (wrapper) |
| Phần được giữ lại | riscv-dbg: toàn bộ `src/` (gồm cả các file DTM/CDC không dùng, để nguyên bản), `debug_rom/`, `doc/` (3 file), LICENSE, README, CHANGELOG, `Bender.yml`, `src_files.yml`. Bỏ `tb/`, `ci/`, `sva/`. common_cells: chỉ `src/fifo_v3.sv`, `include/common_cells/assertions.svh`, LICENSE |

Lý do chọn commit trên nhánh `master` thay vì tag `v0.10.1`: master đã có các sửa lỗi resume/resumeack (giữ yêu cầu resume cho từng hart tới khi được xác nhận, đọc haltreq luôn bằng 0). Nếu gặp lỗi lạ với gdb, phương án dự phòng là lùi về tag `v0.10.1` (`deed17e18c`); các cổng của `dm_top` không đổi giữa hai bản. `tech_cells_generic` **không** được vendor: `dm_top` không dùng cell nào của nó (chỉ `dmi_jtag_tap` dùng `tc_clk_inverter`, `tc_clk_mux2`); `dmi_cdc` cần thêm các file CDC của `common_cells` (`cdc_2phase_clearable`...) nên cũng không được vendor vì đã thay bằng `sysdbg_dtm`.

> Mã tham khảo không được chép vào `rtl/` (quy tắc 3, CLAUDE.md). Mã vendor nằm ở `hw/vendor/riscv_dbg/` (D72) và không bị sửa.

# Tổng quan

## Tính năng

- Run-control: halt, resume, single-step; truy cập GPR qua abstract command *Access Register* và program buffer (8 từ, `ProgBufSize = 8`).
- Kiểu **execution-based** (Debug Spec phụ lục A.2): hart chạy vòng chờ (park loop) trong debug ROM do DM cấp qua một cổng bộ nhớ; không phải sửa datapath của lõi.
- DM đặt được ở địa chỉ bất kỳ (tham số `DmBaseAddress`); khác 0 thì cần hai thanh ghi scratch (`dscratch0/1`).
- System Bus Access 32 hoặc 64 bit, cỡ truy cập 8/16/32 (64 nếu `BusWidth = 64`), `sbreadonaddr`, `sbreadondata`, `sbautoincrement`.
- Tối đa 2^20 hart qua một DM (tham số `NrHarts`); `DataCount = 2` thanh ghi dữ liệu (`data0`, `data1`).
- Không hỗ trợ (theo upstream): trigger module, quick access, truy cập bộ nhớ bằng abstract command, authentication, halt group, ngoại vi kích hoạt.

## Vị trí trong hệ thống gốc

Gồm hai phần: DM (`dm_top`) và DTM JTAG (`dmi_jtag` + `dmi_jtag_tap` + `dmi_cdc`). Ibex nối vào DM bằng `debug_req_i` (hart vào debug mode) và vào cổng bộ nhớ slave của DM cho debug ROM/RAM tại `DmHaltAddr` / `DmExceptionAddr`.

# Kiến trúc

## Block diagram

![Sơ đồ khối hệ thống debug — của upstream: `doc/debugsys_schematic.svg` (bản sao ở `diagrams/`)](diagrams/debugsys_schematic.svg){width=85%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `dm_pkg` | `src/dm_pkg.sv` | Kiểu và hằng của Debug Spec: `dmi_req_t`, `dmi_resp_t`, `command_t`, `hartinfo_t`, `ProgBufSize`, `DataCount`, `DataAddr`, `HaltAddress` |
| `dm_csrs` | `src/dm_csrs.sv` | Thanh ghi DM (dmcontrol, dmstatus, abstractcs, command, data, progbuf, sbcs...), FIFO phản hồi DMI (`fifo_v3`) |
| `dm_mem` | `src/dm_mem.sv` | Bộ nhớ debug nhìn từ hart: cờ GO/RESUME, ROM, abstract command, progbuf, data; sinh `debug_req_o`, `halted`, `resuming` |
| `debug_rom` | `debug_rom/debug_rom.sv` | Mã park loop (sinh từ `debug_rom.S`), bản hai scratch dùng khi `DmBaseAddress != 0`; `debug_rom_one_scratch.sv` cho DM ở trang 0 |
| `dm_sba` | `src/dm_sba.sv` | Máy trạng thái System Bus Access, master `req/gnt/r_valid` |
| `dm_top` | `src/dm_top.sv` | Top: nối ba khối trên |
| `dm_obi_top` | `src/dm_obi_top.sv` | Bọc OBI (thêm `gnt`, `rvalid`); không dùng, mô hình tương ứng nằm trong `sysdbg.sv` |
| `dmi_jtag`, `dmi_jtag_tap`, `dmi_cdc` | `src/` | DTM JTAG + CDC (thay bằng `sysdbg_dtm`) |
| `fifo_v3` | `common_cells/src/fifo_v3.sv` | FIFO đồng bộ dùng cho hàng đợi phản hồi DMI |

# Giao tiếp

## Cổng tín hiệu

Cổng của `dm_top` (độ rộng với `NrHarts = 1`, `BusWidth = 32`):

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk_i`, `rst_ni` | in | 1 | Clock; reset bất đồng bộ mức thấp, nối reset nguồn, **không** nối reset hệ thống |
| `ndmreset_o`, `ndmreset_ack_i` | out, in | 1 | Yêu cầu reset hệ thống; xung xác nhận khi reset xong (đặt cờ `havereset`) |
| `dmactive_o` | out | 1 | DM đang bật |
| `debug_req_o` | out | `NrHarts` | Yêu cầu hart vào debug mode |
| `hartinfo_i`, `unavailable_i`, `next_dm_addr_i`, `testmode_i` | in | — | Thông tin hart, trạng thái không khả dụng, địa chỉ DM kế, chế độ test |
| `slave_*` | in/out | 32 | Cổng bộ nhớ slave: `req`, `we`, `addr`, `be`, `wdata` vào; `rdata` ra (trả ở chu kỳ sau yêu cầu, không có `gnt`/`rvalid`) |
| `master_*` | out/in | 32 | Cổng SBA: `req`, `add`, `we`, `wdata`, `be` ra; `gnt`, `r_valid`, `r_err`, `r_other_err`, `r_rdata` vào |
| `dmi_rst_ni`, `dmi_req_*`, `dmi_resp_*` | in/out | — | Giao diện DMI: `valid/ready`, `dmi_req_t` (addr 7 bit, op 2 bit, data 32 bit), `dmi_resp_t` (data, resp 2 bit) |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `NrHarts` | 1 | Số hart |
| `BusWidth` | 32 | Độ rộng bus của cổng slave và SBA (32 hoặc 64) |
| `DmBaseAddress` | `'h1000` | Địa chỉ nền của vùng debug trên bus hệ thống |
| `SelectableHarts` | tất cả | Mặt nạ hart có mặt |
| `ReadByteEnable` | 1 | Phát `master_be_o` cả khi đọc |
| `MaxRegisterAccessWidth` | `BusWidth` | Độ rộng tối đa của Access Register (32 hoặc 64) |

## Giao thức và timing

- **Cổng slave:** `dm_top` không có `gnt`/`rvalid`; luôn nhận yêu cầu và đặt `rdata` ở chu kỳ sau. Thêm `gnt = 1` và `rvalid` trễ một chu kỳ (đúng như `dm_obi_top`) để nối với bus có handshake; việc này làm ở `sysdbg.sv`.
- **Cổng SBA:** `req` giữ tới khi `gnt`; một yêu cầu có đúng một phản hồi `r_valid` (sau `gnt`, ít nhất chu kỳ kế). `r_err_i` -> `sberror = 2`; kích thước không hỗ trợ -> 4; lệch địa chỉ -> 3.
- **DMI:** `dmi_resp_ready_i` nên luôn 1 (DM giữ một hàng đợi phản hồi 2 phần tử); `dmi_rst_ni` là xung xóa đồng bộ hàng đợi khi DTM hủy giao dịch.
- Giới hạn của upstream (README): clock JTAG phải thấp hơn clock hệ thống.

# Mô tả chức năng

Nhận halt: ghi `dmcontrol.haltreq`; `dm_mem` đặt `debug_req_o`; hart vào debug mode, nhảy tới `DmHaltAddr`, ghi mã hart vào `HALTED` (offset `0x100`) rồi thăm dò cờ ở `0x400 + hart` (bit 0 GO, bit 1 RESUME). Abstract command: DM nạp mã vào vùng `AbstractCmd`, đặt GO, hart ghi `GOING` (`0x108`), chạy lệnh, rồi ghi `HALTED` lại; lỗi lệnh ghi `EXCEPTION` (`0x118`). Resume: ghi `dmcontrol.resumereq`, hart thấy cờ RESUME, ghi `RESUMING` (`0x110`) và thoát debug mode. Bản đồ chi tiết: `src/dm_mem.sv`.

# Số liệu upstream công bố

| Chỉ số | Giá trị | Chip / tool / điều kiện | Nguồn |
|---|---|---|---|
| Diện tích, Fmax | Không công bố | — | README/doc của upstream không có số tổng hợp |
| Kiểm chứng | Dùng được với OpenOCD (riscv-openocd), testbench riêng trong `tb/`, `riscv-tests/debug` | Theo README upstream | `README.md` mục Tests |

> Không có số liệu để so sánh. Số của đồ án (khi có) tự đo cùng điều kiện (quy tắc 4, CLAUDE.md).

# Đo lại trong đồ án (cùng điều kiện)

**Chưa đo.** Tổng hợp Quartus cho SYSDBG (cả `dm_top` lẫn bản có `sld_virtual_jtag`) do phiên chính làm một lượt sau khi gộp các ngoại vi (kế hoạch bước 3); số sẽ nằm ở `results/syn_fpga/`. Khả năng biên dịch của mã vendor trong flow của repo: biên dịch được bằng **Verilator 5.054** (cocotb), **không** biên dịch được bằng Icarus Verilog 13.0 (lỗi cú pháp ở `fifo_v3.sv:148` trong macro assertion, `dm_csrs.sv:259` ở `always_comb (* xprop_off *)`, và `debug_rom.sv:23`; kiểm bằng `iverilog -g2012 -s dm_top -f hw/ip/sysdbg/dv/dm_adhoc.f`).

# So sánh với thiết kế của đồ án

| Tiêu chí | riscv-dbg | Đồ án (SYSDBG) |
|---|---|---|
| DM | `dm_top` | Dùng nguyên `dm_top`, `NrHarts = 1`, `DmBaseAddress = 0x1A11_0000` |
| DTM | `dmi_jtag` + `dmi_jtag_tap` (TAP JTAG 5 chân, IR 5 bit) | `sysdbg_dtm` tự viết: giao diện quét di động (không TAP), IDCODE/DTMCS/DMI theo Debug Spec 6.1, CDC hai pha tự viết |
| CDC TCK <-> clk | `dmi_cdc` (`cdc_2phase_clearable` của common_cells) | Bắt tay toggle + 2 FF trong `sysdbg_dtm`, không phụ thuộc thêm thư viện |
| Đường JTAG | 4 chân TCK/TMS/TDI/TDO | FPGA: `sld_virtual_jtag` qua USB-Blaster (không tốn chân); dự phòng: TAP upstream ra header GPIO |
| Bus slave/master | logint, OBI qua `dm_obi_top` | req/gnt/rvalid; nối crossbar AXI bằng adapter khi ghép SoC (chưa làm, D54) |
| Mô phỏng | Verilator, Questa | Verilator (DM); Icarus + Verilator (DTM) |

# Kiểm chứng

Mã vendor **chưa** được chạy lại testbench riêng của upstream (đã bỏ `tb/`). Tích hợp được kiểm bằng bench `dm` của SYSDBG (TEST-SYSDBG2, TEST-SYSDBG3, xem `hw/ip/sysdbg/doc/SPEC.md`): dmactive, halt/resume với hart giả, ndmreset, abstract command và vùng dữ liệu, debug ROM khớp `debug_rom.sv`, SBA 8/16/32 bit, lỗi bus/lệch/bận. Chưa thử OpenOCD/gdb (D54).

# Nhận xét và bài học áp dụng

- Dùng nguyên DM: logic halt/resume/abstract command/SBA đã được kiểm chứng ngoài đồ án; đồ án chỉ phải chứng minh phần tích hợp.
- `dmi_resp_ready_i` luôn 1 và hàng đợi phản hồi 2 phần tử cho phép DTM đơn giản; `dmi_rst_ni` là cơ chế xóa khi `dmihardreset`.
- Mã vendor dùng cú pháp mà Icarus không biên dịch: flow lint/mô phỏng chuẩn của đồ án cần hỗ trợ file "chỉ Verilator" (đề xuất ở `hw/ip/sysdbg/doc/SPEC.md`, TBD-001).
- Rủi ro: chưa kiểm với OpenOCD thật; DM ghi `debug_req_o` mức, Ibex phải nối `debug_req_i` và bật `DbgTriggerEn` nếu muốn breakpoint phần cứng (quyết định khi ghép SoC).

# Phụ lục: tái tạo kết quả

```bash
source env.sh
python3 hw/ip/sysdbg/dv/run_dm_adhoc.py            # bench dm: biên dịch dm_top vendor bằng Verilator
```
