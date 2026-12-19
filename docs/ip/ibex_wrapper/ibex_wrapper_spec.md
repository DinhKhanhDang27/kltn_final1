---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "ibex_wrapper"
subtitle: "CPU Ibex vendor (small) cùng hai cầu OBI→AXI: hai master AXI4 cho crossbar"
doc_id: "BLK-IBEXW-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "ibex_wrapper"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/ibex_wrapper/ibex_wrapper.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho ibex_wrapper (D84, D87, D91)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `ibex_wrapper`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-IB*` test của bench `ibex` · `W*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`ibex_wrapper` đóng gói CPU Ibex (mã vendor nguyên vẹn, cấu hình `small`, D26) và hai cầu `obi_axi_bridge` thành một khối có hai master AXI4 cho `axi_xbar`: **M0** nạp lệnh (chỉ đọc) và **M1** dữ liệu (D84). Khối cũng nhận ngắt từ `intmap` và TIMER, địa chỉ boot và reset từ SYSCTRL (`rst_cpu_no`, D87).

Hành vi quan sát được:

- Sau reset Ibex nạp lệnh từ `boot_addr_i + 0x80` qua M0, thực hiện chương trình và truy cập dữ liệu qua M1.
- `irq_software_i`, `irq_timer_i`, `irq_fast_i[14:0]` đi thẳng vào Ibex (ngắt mức); `irq_external_i` và `irq_nm_i` nối 0.
- Ibex đặt `mtvec` ở chế độ vectored: ngắt đi tới `BASE + 4·cause`, ngoại lệ đi tới `BASE`.
- Lỗi bus AXI (`resp` ≠ OKAY) thành `instr_err_i` / `data_err_i` của Ibex.

**Bao gồm:** nối Ibex, hai cầu OBI→AXI, buộc hằng các cổng Ibex không dùng. **Không bao gồm:** chính CPU Ibex (mã vendor, được upstream kiểm chứng; đồ án không kiểm lại), debug module (D79: debug qua cầu JTAG → AXI nên `debug_req_i` nối 0 ở top), icache, PMP, ECC/lockstep, CHERIoT, `irq_external_i`, NMI.

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE115F29C7 (D7); thanh ghi chung dạng flip-flop (`RegFileFF`) |
| Chế độ hoạt động và tải | CPU 50 MHz (D27); một giao dịch outstanding mỗi cổng |
| Bối cảnh bảo mật / đặc quyền | Chạy ở chế độ M (không PMP); `AxProt` phân biệt lệnh/dữ liệu |
| Phụ thuộc bên ngoài | Ibex vendor (`vendor/ibex`, VND-IBEX-001) qua `ibex_vendor.f`; `obi_axi_bridge` (BLK-OBIAXI-001) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Ibex `small` nạp lệnh và chạy chương trình qua M0, M1 | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Ngắt timer, phần mềm, fast vào Ibex | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | Địa chỉ boot cấu hình được | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-004 | `AxProt` phân biệt cổng lệnh/dữ liệu; cổng lệnh chỉ đọc | Bắt buộc | Luôn có | REQ-IF-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Chạy BootROM, bootloader, firmware chính | CPU chạy được chương trình | RV32IMC | SoC không khởi động | REQ-FUNC-001 | D26, D84 |
| FEAT-002 | UART, TIMER, SHA, DMA báo xong bằng ngắt | Nhận ngắt đúng nguồn | `mcause` đúng | Firmware không biết sự kiện | REQ-FUNC-002 | D86, D90, D91 |
| FEAT-003 | BootROM ở địa chỉ cố định | Điểm vào reset cấu hình được | `boot_addr_i` | CPU nạp lệnh sai chỗ | REQ-FUNC-003 | D84 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | `vendor/ibex/SPEC.md` (VND-IBEX-001), Ibex commit `741f02a`; `vendor/ibex/doc` | Cổng `ibex_top`, chế độ `mtvec`, địa chỉ reset, giao diện bộ nhớ | Mã Ibex được giữ nguyên; hành vi CPU do upstream bảo đảm |
| REF-002 | `docs/ip/obi_axi_bridge/obi_axi_bridge_spec.md` (BLK-OBIAXI-001) | Cầu OBI→AXI | Hợp đồng của hai cầu |
| REF-003 | RISC-V Privileged Architecture (mcause, mtvec, mie) | Mã nguyên nhân ngắt | Chưa đối chiếu điều khoản cụ thể (TBD-003) |

## Nguồn sự thật và xử lý mâu thuẫn

1. Tài liệu Ibex quy định hành vi CPU; BLK-OBIAXI-001 quy định hành vi cầu.
2. Quyết định đã chốt (`notes/decisions.md`: D26, D79, D84, D87, D91) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/ibex_wrapper/ibex_wrapper.yml` (D24); danh sách file Ibex: `ibex_vendor.f` do `util/vendor/ibex_filelist.py` sinh từ fusesoc của chính Ibex.
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| RISC-V | RV32I + M (fast) + Zca; không B, không PMP | CPU | `small` (D26) | Không debug module, không icache |
| AMBA AXI4 | Subset | Hai master giao dịch đơn | – | Xem BLK-OBIAXI-001 |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Sau khi `rst_ni` nhả, Ibex **PHẢI** nạp lệnh qua M0 và thực hiện đúng chương trình RV32IM (load/store/ALU/nhân, `lui`/`addi`/`jal`) và truy cập dữ liệu qua M1; store byte/half **PHẢI** chỉ ghi các byte đích (`be` → `wstrb`). | D84 | Mọi cấu hình | Mô phỏng Verilator với Ibex thật: TEST-IB1, IB3, IB4; mutant W6, W7, W8, W11, W12 |
| REQ-FUNC-002 | `irq_timer_i`, `irq_software_i`, `irq_fast_i[0]` **PHẢI** làm Ibex vào trình xử lý với `mcause` bằng `0x8000_0007`, `0x8000_0003`, `0x8000_0010`; khi không có ngắt Ibex **PHẢI** không vào trình xử lý. | D86, D91 | Mọi cấu hình | Mô phỏng: TEST-IB2; mutant W1, W2, W3 |
| REQ-FUNC-003 | `boot_addr_i` **PHẢI** quyết định địa chỉ lệnh đầu tiên (`boot_addr_i + 0x80`); `fetch_enable` **PHẢI** bật (Ibex chạy). | REF-001 | Mọi cấu hình | Mô phỏng: TEST-IB1, IB5; mutant W4, W5 |
| REQ-FUNC-004 | `rst_ni` về 0 **PHẢI** đưa Ibex về trạng thái ban đầu; sau khi nhả, chương trình chạy lại từ đầu. | D87 | Mọi cấu hình | Mô phỏng: TEST-IB4 |
| REQ-IF-001 | Cổng M0 **PHẢI** chỉ đọc (`AxProt = 3'b100`, không AW/W); cổng M1 **PHẢI** có `AxProt = 3'b000`. | D84 | Mọi cấu hình | Mô phỏng: monitor `AxProt` trong TEST-IB1, IB5; mutant W6, W9, W10 |
| REQ-IF-002 | Các cổng Ibex không dùng (checking, lockstep, icache RAM cfg, revocation, scramble, CHERIoT, NMI, ngắt ngoài) **PHẢI** được buộc hằng hoặc để hở có chủ đích, không gây cảnh báo lint ngoài waiver có lý do. | D26 | Mọi cấu hình | `make lint IP=ibex_wrapper` (waiver trong `lint/ibex_wrapper.vlt`) |
| REQ-PPA-001 | Trên FPGA khối **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-SMALL | FEAT-001…004 | icache, PMP, ECC, lockstep, CHERIoT, debug module | ID 4 bit | Cấu hình duy nhất của SoC (D26) | Mô phỏng Verilator, mutation |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `ibex_top` (vendor) | CPU RV32IMC | OBI lệnh và dữ liệu, ngắt, boot | CLK-SYS / RST-CPU | Bên trong Ibex |
| `u_instr_bridge` | Cổng lệnh OBI → M0 | OBI, AXI4 | CLK-SYS / RST-CPU | Xem BLK-OBIAXI-001 |
| `u_data_bridge` | Cổng dữ liệu OBI → M1 | OBI, AXI4 | CLK-SYS / RST-CPU | Xem BLK-OBIAXI-001 |

## Block diagram

![ibex_wrapper — vẽ cho đồ án từ rtl/ibex_wrapper/ibex_wrapper.sv (nguồn docs/ip/ibex_wrapper/ibex_wrapper_block.dgm.yml)](ibex_wrapper_block.svg){width=92%}

## Giao dịch và luồng dữ liệu

1. Ibex phát yêu cầu nạp lệnh trên cổng lệnh OBI; `u_instr_bridge` đổi thành AR trên M0 và trả lệnh.
2. Lệnh load/store phát trên cổng dữ liệu OBI; `u_data_bridge` đổi thành AR hoặc AW + W trên M1 và trả dữ liệu hoặc xác nhận.
3. Ngắt vào Ibex qua `irq_*`; Ibex nhảy tới `mtvec.BASE + 4·cause` (vectored).

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | M0 không bao giờ ghi (AW/W không có) | TB nối AW/W của M0 về hằng; TEST-IB1 chạy được |
| INV-002 | `AxProt` của M0 = `100`, của M1 = `000` | Monitor trong TEST-IB1, IB5 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-M0 | AXI4 master, chỉ đọc, 32 bit | Nạp lệnh | Ra/vào | CLK-SYS | Bắt buộc | Mọi |
| IF-M1 | AXI4 master, 32 bit | Dữ liệu | Ra/vào | CLK-SYS | Bắt buộc | Mọi |
| IF-IRQ | Mức | Ngắt vào Ibex | Vào | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/ibex_wrapper/ibex_wrapper.sv`. Cổng AXI: `m0_*` (AW/W/B không dùng ở thực tế vì M0 chỉ đọc, nhưng có trong khối để hai master cùng dạng) và `m1_*`, mỗi cổng gồm AW, W, B, AR, R như `obi_axi_bridge` (không có `rid`, `bid`, `rlast`).

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i`, `rst_ni` | vào | 1 | Clock; reset bất đồng bộ mức thấp (`rst_cpu_no`) | – | Clock/Reset | – | – | Mọi |
| `boot_addr_i` | vào | 32 | Địa chỉ boot; lệnh đầu ở `boot_addr_i + 0x80` | CLK-SYS | Cấu hình | – | Tĩnh | Mọi |
| `irq_software_i`, `irq_timer_i` | vào | 1 | Ngắt phần mềm (từ `intmap`), ngắt thời gian (từ TIMER) | CLK-SYS | Ngắt | 0 | Mức | Mọi |
| `irq_fast_i` | vào | 15 | Ngắt nhanh từ `intmap` | CLK-SYS | Ngắt | 0 | Mức | Mọi |
| `debug_req_i` | vào | 1 | Yêu cầu debug (dự phòng, nối 0 ở top, D79) | CLK-SYS | Điều khiển | 0 | Mức | Mọi |
| `core_sleep_o`, `double_fault_seen_o` | ra | 1 | Trạng thái của Ibex | CLK-SYS | Trạng thái | 0 | Mức | Mọi |
| `m0_*`, `m1_*` | vào/ra | AXI4 | Hai master AXI4 | CLK-SYS | Giao thức | `valid` = 0 | Cạnh lên | Mọi |

## Hành vi giao thức

Theo BLK-OBIAXI-001 (cầu) và tài liệu Ibex (OBI). Ibex đặt `mtvec` ở chế độ vectored nên mọi bảng vector **PHẢI** có mục cho từng `cause` được bật (mỗi mục là một lệnh nhảy 4 byte).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_timer_i` | Mức cao | TIMER chế độ 64 bit | TIMER hạ mức (ghi `CMP`) | `mie.MTIE` | Không | 0 |
| `irq_software_i` | Mức cao | `intmap.SW_IRQ` | Ghi 0 | `mie.MSIE` | Không | 0 |
| `irq_fast_i[i]` | Mức cao | `intmap` | IP nguồn hạ mức | `mie[16 + i]` | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Reset | `rst_ni` nối `rst_cpu_no` của SYSCTRL (D87). | Đã chốt |
| Bảng vector | Firmware/BootROM **PHẢI** đặt bảng vector (mục nhảy tới trình xử lý) ở `mtvec.BASE` (căn 256 byte). | Đã chốt |
| Crossbar | M0 nối master 0, M1 nối master 1 của `axi_xbar`. | Đã chốt |
| Debug | `debug_req_i` nối 0 ở top (D79). | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 của SoC | Một miền duy nhất | Ibex có clock gating bên trong (`prim_clock_gating`); không đổi miền |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-CPU | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Ibex và hai cầu | Đồng bộ với CLK-SYS ở mức hệ thống | Trạng thái ban đầu của Ibex; cầu rảnh |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24). Tham số Ibex cố định trong RTL theo cấu hình `small` (D26): `BaseIsa = RV32I`, `RV32M = RV32MFast`, `RV32B = None`, `RV32ZC = Zca`, `RegFile = FF`, không icache, không PMP, `MHPMCounterNum = 0`, `SecureIbex = 0`.

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `IdWidth` | Độ rộng ID AXI | 4 | ≥ 1 | bit | – | Độ rộng `m*_awid_o`, `m*_arid_o` |
| `HartId` | `mhartid` | 0 | 32 bit | – | – | Giá trị CSR `mhartid` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| Địa chỉ, dữ liệu | 32 | Little-endian | – | – |
| `mcause` ngắt | 32 | Bit 31 = 1, mã = 7 (timer), 3 (phần mềm), 16 + i (fast i) | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Theo Ibex (tài liệu vendor).

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Nạp lệnh | Ibex cần lệnh | Cầu lệnh phát AR trên M0 | Lệnh về Ibex | Phụ thuộc bộ nhớ |
| OP-002 Truy cập dữ liệu | load/store | Cầu dữ liệu phát AR hoặc AW + W trên M1 | Dữ liệu hoặc xác nhận | Phụ thuộc bộ nhớ |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Nạp một lệnh sau reset | `m0_ar*`, `m0_r*` | TBD-002 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Mỗi cầu chỉ một giao dịch outstanding nên CPU chờ mỗi lệnh/dữ liệu một lượt AXI đầy đủ; hiệu năng CPI chưa đo (TBD-001).

## Bộ nhớ và lưu trữ

Không có bộ nhớ trong khối (flip-flop của thanh ghi Ibex nằm trong `ibex_top`).

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: IP không có thanh ghi (các CSR do Ibex định nghĩa).

## Trình tự lập trình

Không áp dụng.

## Kết nối thanh ghi với thiết kế

Không áp dụng.

## Hành vi truy cập bus

Không áp dụng.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | `resp` AXI lỗi | `instr_err_i`/`data_err_i` của Ibex: ngoại lệ truy cập bus | Ngoại lệ | Firmware xử lý | Không áp dụng |
| ERR-002 | Slave không trả lời | Ibex treo (không timeout) | Không | Reset; TBD-004 của BLK-OBIAXI-001 | Không áp dụng |

# Hiệu năng, công suất và diện tích

Chưa đo: `sv2v` (bản trong env) không phân tích được mã vendor Ibex (lỗi cú pháp `[->` trong macro `ASSERT` của `prim_sync_reqack.sv`), nên Quartus chưa chạy cho khối này (TBD-007: tìm đường tổng hợp, ví dụ định nghĩa `SYNTHESIS` hoặc Quartus đọc SystemVerilog trực tiếp). Không có số LE/Fmax; REQ-PPA-001 chưa kiểm.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=ibex_wrapper`: Verilator `-Wall` sạch với waiver có lý do trong `lint/ibex_wrapper.vlt` (mã vendor bị bỏ qua; `PINCONNECTEMPTY` cho đầu ra Ibex không dùng), Verible lint và format sạch; bước Icarus bị bỏ qua vì mã Ibex dùng SystemVerilog Icarus không hỗ trợ. `ibex_wrapper.sv` dùng Emacs verilog-mode AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `ibex_wrapper` | Top | – | CLK-SYS / RST-CPU | Mọi cổng |
| `ibex_top` | CPU (vendor) | `u_ibex` | CLK-SYS / RST-CPU | OBI, ngắt |
| `obi_axi_bridge` | Cầu OBI→AXI | `u_instr_bridge`, `u_data_bridge` | CLK-SYS / RST-CPU | OBI, AXI4 |

## Giả định tổng hợp

Mã Ibex dùng `prim_clock_gating` generic (cổng chốt clock); Quartus cần xử lý khi tổng hợp (xem Hiệu năng). Không bộ nhớ khối trong khối này.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Phạm vi kiểm chứng của đồ án là **phần nối dây và tích hợp** (wrapper, hai cầu, ngắt, boot); lõi Ibex là mã vendor nguyên vẹn, không kiểm lại (D57). Test chạy Ibex thật dưới Verilator với bộ nhớ `AxiRam`/`AxiRamRead` (cocotbext-axi, D96) dùng chung một vùng nhớ, chương trình RV32IM viết tay (bộ ráp nhỏ trong test, không dùng toolchain ngoài). Build Verilator không dùng `-Wall` (cờ `verilator_args` trong `tests.yml`) vì mã vendor có cảnh báo.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-IB1 | REQ-FUNC-001, 003, REQ-IF-001 | `test_ib1_alu_ls_mul`: chương trình có `lui`, `addi`, `sw`, `lw`, `mul`, `add`, `jal` | Giá trị đúng trong RAM; `AxProt` đúng | Có định hướng | default |
| TEST-IB2 | REQ-FUNC-002 | `test_ib2_interrupts`: bật `mie`, `mstatus.MIE`; nâng lần lượt timer, phần mềm, fast0; bảng vector + trình xử lý ghi `mcause` | `mcause` = `0x80000007`, `0x80000003`, `0x80000010`; không ngắt thì không vào | Có định hướng | default |
| TEST-IB3 | REQ-FUNC-001 | `test_ib3_byte_half_stores`: `sw`, `sb`, `sh` | Chỉ các byte đích bị ghi | Có định hướng | default |
| TEST-IB4 | REQ-FUNC-004 | `test_ib4_reset_restarts`: reset giữa chừng | Chạy lại từ đầu | Có định hướng | default |
| TEST-IB5 | REQ-FUNC-003, REQ-IF-001 | `test_ib5_boot_address`: `boot_addr_i = 0x400` | Chạy từ `0x480` | Có định hướng | default |

## Mô hình tham chiếu và vector chính thức

Không có mô hình lệnh độc lập (không dùng ISS): kết quả mong đợi tính tay trong test. Không có vector chính thức cho khối nối dây. Kiểm tra tuân thủ ISA đầy đủ (riscv-arch-test) chưa làm (TBD-005).

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA và coverage chức năng (TBD-006) | – |

## Mutation test

Nguồn: `dv/ibex_wrapper/ibex_wrapper_mutants.yml` (chỉ mã nối dây của đồ án; chỉ Verilator); chạy `make mutate IP=ibex_wrapper`.

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| W1 | `irq_timer_i` không nối | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W2 | `irq_software_i` không nối | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W3 | `irq_fast_i` không nối | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W4 | `boot_addr_i` không nối | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W5 | `fetch_enable_i` = Off | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W6 | Cầu lệnh nhận `we_i = 1` | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W7 | Cầu dữ liệu: ghi bị coi là đọc | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W8 | Cầu dữ liệu: `be` luôn `1111` | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W9 | Cầu lệnh dùng `AxProt` của cổng dữ liệu | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W10 | Cầu dữ liệu dùng `AxProt` của cổng lệnh | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W11 | Dữ liệu ghi lấy từ địa chỉ | default: 1/5 test FAIL (dừng ở test FAIL đầu) |
| W12 | Dữ liệu đọc về Ibex là 0 | default: 1/5 test FAIL (dừng ở test FAIL đầu) |

## Kết quả

Nguồn: `results/sim/ibex_wrapper/summary.csv` (chạy 2026-12-15 trên cây làm việc chưa commit).

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | ibex | Verilator 5.054 | default (5 test: IB1…IB5) | 5 | 0 |
| mutation | ibex | Verilator 5.054 | default | 12/12 mutant bị bắt | 0 lọt |

Lint: Verilator `-Wall` sạch (waiver có lý do), Verible lint và format sạch. Quartus: chưa đo (xem Hiệu năng).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97); `scan_rst_ni` nối 1 |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27) | `derive_clock_uncertainty` | Một nhóm | `fpga/de2-115/synth_ip/<tên>.sdc` (sinh tự động) |

## Ngân sách timing giao tiếp

Đường từ `rvalid`/`rdata` AXI qua cầu tới đầu vào dữ liệu của Ibex là tổ hợp (BLK-OBIAXI-001); đường nạp lệnh và đường load là các đường găng tiềm năng của SoC. Bên tích hợp **PHẢI** tính vào ngân sách.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Thanh ghi chung Ibex ở dạng flip-flop; Quartus cần xử lý cổng chốt clock của `prim_clock_gating` generic (xem Hiệu năng) |
| ASIC | Hoãn (D97) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Không PMP: mã chạy ở chế độ M có toàn quyền truy cập mọi thứ crossbar cho phép | Không áp dụng |
| Độ tin cậy | Lỗi AXI thành ngoại lệ bus của Ibex; không timeout (ERR-002) | REQ-FUNC-001 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `ibex_wrapper.sv` (nối cầu dữ liệu) | TEST-IB1, IB3, IB4; W6, W7, W8, W11, W12 | Mô phỏng, mutation | default | PASS (`results/sim/ibex_wrapper/summary.csv`) |
| REQ-FUNC-002 | `irq_*` | TEST-IB2; W1, W2, W3 | Mô phỏng, mutation | default | PASS (`results/sim/ibex_wrapper/summary.csv`) |
| REQ-FUNC-003 | `boot_addr_i`, `fetch_enable_i` | TEST-IB1, IB5; W4, W5 | Mô phỏng, mutation | default | PASS (`results/sim/ibex_wrapper/summary.csv`) |
| REQ-FUNC-004 | `rst_ni` | TEST-IB4 | Mô phỏng | default | PASS (`results/sim/ibex_wrapper/summary.csv`) |
| REQ-IF-001 | tham số `AxProt` | Monitor TEST-IB1, IB5; W6, W9, W10 | Mô phỏng, mutation | default | PASS (`results/sim/ibex_wrapper/summary.csv`) |
| REQ-IF-002 | cổng Ibex không dùng | `make lint IP=ibex_wrapper` | Lint | – | Sạch |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | default | Chưa đo |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Ibex `small` đúng như upstream (commit `741f02a`) | Hành vi CPU | Đã chốt |
| D26 | Quyết định | Cấu hình Ibex `small` | Tham số | Đã chốt |
| D79 | Quyết định | Debug qua cầu JTAG → AXI, không debug module | `debug_req_i` = 0 | Đã chốt |
| D84 | Quyết định | Ibex vendor + cầu OBI→AXI tự viết + `ibex_wrapper` AUTO | Lý do tồn tại của IP | Đã chốt |
| D87 | Quyết định | `rst_cpu_no` | Reset | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-001 | Chưa quyết | Đo CPI/hiệu năng; nhiều outstanding | Tốc độ CPU | Sau lần chạy board đầu |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | Đối chiếu điều khoản RISC-V Privileged | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-004 | Chưa quyết | Timeout bus | Chống treo | Sau lần chạy board đầu |
| TBD-005 | Chưa quyết | Kiểm tuân thủ ISA (riscv-arch-test) | Kiểm chứng | Khi có firmware |
| TBD-006 | Chưa quyết | SVA/coverage | Kiểm chứng | Nếu cần |
| TBD-007 | Chưa quyết | Đường tổng hợp Ibex vendor cho Quartus (sv2v lỗi) | PPA | Việc tiếp theo |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Vectored | Chế độ `mtvec`: ngắt đi tới `BASE + 4·cause`, ngoại lệ đi tới `BASE` (Ibex cố định chế độ này) |
| Hart | Một luồng thực thi RISC-V |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D26, D79, D84, D87, D97 trong `notes/decisions.md`; VND-IBEX-001.
