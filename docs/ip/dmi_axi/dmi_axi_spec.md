---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "dmi_axi"
subtitle: "Cầu DMI sang AXI4 master theo System Bus Access của Debug Spec 0.13.2"
doc_id: "BLK-DMIAXI-001"
version: "0.1"
date: "2026-12-22"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "dmi_axi"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/dmi_axi/dmi_axi.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-22"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK cho cầu dmi_axi (D109)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `dmi_axi`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-DA*` test của bench `sba` · `TEST-TJ*` test mức SoC · `A*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

DE0-Nano không có cổng UART (D107). Đường nạp và quan sát SoC là JTAG qua chính cáp USB-Blaster đã nạp bitstream (D108). `dmi_axi` là nửa sau của cầu JTAG → AXI (D80): nó nhận yêu cầu DMI từ `sysdbg_dtm` và làm master AXI4 thứ tư (M3) của crossbar, để PC đọc/ghi một word bất kỳ trên bus, nạp chương trình vào SRAM và phát yêu cầu reset hệ thống.

Bản đồ thanh ghi theo tập con System Bus Access (SBA) của RISC-V Debug Spec 0.13.2 (D109), nên có đặc tả gốc để dẫn chứng và OpenOCD có thể dùng lại về sau.

Hành vi quan sát được:

- `dmcontrol` (0x10): `dmactive` giữ khối SBA ở reset khi bằng 0; ghi `ndmreset = 1` cùng `dmactive = 1` phát xung `ndmreset_o` một chu kỳ.
- `dmstatus` (0x11) chỉ đọc, `version = 2`, `authenticated = 1`.
- `sbcs` (0x38), `sbaddress0` (0x39), `sbdata0` (0x3C) theo Debug Spec §3.12.18, §3.12.19, §3.12.23, chỉ truy cập 32 bit.
- Mỗi truy cập bus là một giao dịch AXI4 một beat; lỗi bus và lỗi cấu hình hiện ở `sberror`.
- Reset hệ thống (`rst_sys_ni = 0`) hủy giao dịch đang bay với `sberror = 7`.

**Bao gồm:** giải mã thanh ghi DMI, FSM bus AXI, xung `ndmreset`. **Không bao gồm:** lớp quét JTAG và CDC (`sysdbg_dtm`), TAP (`sld_virtual_jtag` ở `chip_de0nano`), dừng/bước CPU, abstract command, program buffer, truy cập 8/16/64 bit, timeout bus.

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97), DE0-Nano (D107) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6; thuần logic và thanh ghi |
| Chế độ hoạt động và tải | Một giao dịch mỗi lúc; PC điều khiển qua `quartus_stp` (mỗi lần quét cách nhau cỡ mili giây) |
| Bối cảnh bảo mật / đặc quyền | Không có xác thực: ai cắm JTAG đều đọc/ghi được bus (chấp nhận cho bring-up, TBD-003) |
| Phụ thuộc bên ngoài | `sysdbg_dtm` (DMI), `axi_xbar` (M3), `sysctrl` (`ndmreset_i`, `rst_sys_no`) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Thanh ghi `dmcontrol`, `dmstatus` (tập con) | Bắt buộc | Luôn có | REQ-FUNC-001, 002 |
| FEAT-002 | SBA đọc/ghi 32 bit qua `sbaddress0`/`sbdata0` | Bắt buộc | Luôn có | REQ-FUNC-003…006 |
| FEAT-003 | Lỗi SBA (`sberror`, `sbbusyerror`) dính, w1c, chặn lệnh | Bắt buộc | Luôn có | REQ-FUNC-007, 008 |
| FEAT-004 | Xung `ndmreset` tới SYSCTRL | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-005 | Hủy giao dịch khi reset hệ thống | Bắt buộc | Luôn có | REQ-RST-002 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-002 | Nạp firmware vào SRAM (`jtag_tool.py load`) | Ghi liên tiếp có tự tăng: một lần quét mỗi word | 4–14 KB | Phải tổng hợp lại để đổi chương trình (≈ 7 phút) | REQ-FUNC-005 | D108 |
| FEAT-002 | Đọc digest SHA-256, thanh ghi, console vòng | Đọc liên tiếp `sbreadondata` | 8 word digest; 1 KB console | Không quan sát được SoC (không có UART) | REQ-FUNC-004 | D107, D109 |
| FEAT-003 | Báo địa chỉ sai khi người dùng gõ nhầm | `sberror = 2` cho vùng trống | DECERR | Công cụ đọc ra rác mà không biết | REQ-FUNC-007 | D93 |
| FEAT-004 | Dọn trạng thái trước khi nạp | Reset hệ thống nhưng giữ CPU (`CPU_CTRL.hold`) | 1 xung | Giao dịch dở của CPU làm kẹt crossbar | REQ-FUNC-002 | D87, D88, D92 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | RISC-V External Debug Support 0.13.2 (`docs/references/specs/riscv-debug-spec-0.13.2.pdf`) | §3.12.1 `dmstatus`, §3.12.2 `dmcontrol`, §3.12.18 `sbcs`, §3.12.19 `sbaddress0`, §3.12.23 `sbdata0` | Vị trí bit đã đối chiếu với PDF khi viết RTL (2026-12-22) |
| REF-002 | ARM IHI 0022 (AMBA AXI) | Quy tắc bắt tay AXI | Như `axi_xbar` |

## Nguồn sự thật và xử lý mâu thuẫn

1. REF-001 quy định ngữ nghĩa thanh ghi SBA; REF-002 quy định giao thức AXI.
2. Quyết định đã chốt (`notes/decisions.md`: D80, D88, D92, D108, D109) quy định hành vi riêng của sản phẩm và các sai khác so với REF-001.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/dmi_axi/dmi_axi.yml` (D24).
5. Thanh ghi viết tay trong RTL (reggen sinh cho APB, không cho DMI); bảng thanh ghi ở mục Thanh ghi là nguồn mô tả.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| RISC-V Debug Spec, System Bus Access | 0.13.2 | Debug Module (chỉ phần SBA) | `sbaccess32`, `sbasize = 32`, `sbreadonaddr`, `sbreadondata`, `sbautoincrement` | `ndmreset` là xung tự xóa (D92); không có hart, abstract command, `hartinfo`; đọc `sbdata0` khi `sbreadondata = 0` không tăng địa chỉ (chỉ tăng sau giao dịch bus thành công) |
| AMBA AXI4 | Subset | Master | Giao dịch đơn | Không burst, không exclusive, ID luôn 0 |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Sau reset, `dmcontrol` **PHẢI** đọc 0, `dmstatus` đọc `0x0000_0082`, `sbcs` đọc `0x2004_0404`; khi `dmactive = 0`, ghi `sbcs`/`sbaddress0`/`sbdata0` **PHẢI** không có tác dụng và không phát bus, và các thanh ghi SBA **PHẢI** về giá trị reset. Địa chỉ DMI khác đọc 0. | REF-001 §3.12.1, §3.12.2; D109 | Mọi cấu hình | TEST-DA1; A15, A18 |
| REQ-FUNC-002 | Ghi `dmcontrol` với bit 0 = 1 và bit 1 = 1 **PHẢI** phát `ndmreset_o = 1` đúng một chu kỳ; đọc lại bit `ndmreset` là 0; ghi với bit 0 = 0 **PHẢI** không phát xung. | D88, D92, D109 | Mọi cấu hình | TEST-DA9, TEST-TJ2; A6 |
| REQ-FUNC-003 | Ghi `sbdata0` khi rảnh và không lỗi **PHẢI** phát đúng một giao dịch ghi AXI (`awaddr = sbaddress0`, `wdata` = giá trị ghi, `wstrb = 4'hF`); ghi `sbaddress0` khi `sbreadonaddr = 1` **PHẢI** phát một giao dịch đọc ở địa chỉ mới và đưa dữ liệu vào `sbdata0`. | REF-001 §3.12.19, §3.12.23 | Mọi cấu hình | TEST-DA2, DA3; A9, A11, A14 |
| REQ-FUNC-004 | Đọc `sbdata0` **PHẢI** trả dữ liệu đang chốt; nếu `sbreadondata = 1` và không bận/lỗi thì **PHẢI** phát thêm một giao dịch đọc ở `sbaddress0`. | REF-001 §3.12.23 | Mọi cấu hình | TEST-DA3, DA4; A8 |
| REQ-FUNC-005 | Khi `sbautoincrement = 1`, `sbaddress0` **PHẢI** tăng 4 sau mỗi giao dịch bus thành công và **PHẢI** không đổi sau giao dịch lỗi hoặc khi không có giao dịch. | REF-001 §3.12.18; D109 | Mọi cấu hình | TEST-DA2, DA4, DA5, DA7; A1, A2 |
| REQ-FUNC-006 | `sbaccess ≠ 2` **PHẢI** cho `sberror = 4`; địa chỉ lệch 4 byte **PHẢI** cho `sberror = 3`; cả hai không phát bus. | REF-001 §3.12.18 | Mọi cấu hình | TEST-DA6; A12, A13, A14 |
| REQ-FUNC-007 | Phản hồi bus DECERR **PHẢI** cho `sberror = 2`; SLVERR **PHẢI** cho `sberror = 7`; dữ liệu đọc lỗi không được chốt. | REF-001 §3.12.18; D109 | Mọi cấu hình | TEST-DA7, TEST-TJ1; A3, A17 |
| REQ-FUNC-008 | `sberror` và `sbbusyerror` **PHẢI** dính tới khi ghi 1 vào đúng bit (w1c); khi một trong hai khác 0 **PHẢI** không phát giao dịch mới. Truy cập `sbaddress0`/`sbdata0` khi `sbbusy = 1` **PHẢI** đặt `sbbusyerror` và không làm gì khác. | REF-001 §3.12.18, §3.12.19, §3.12.23 | Mọi cấu hình | TEST-DA7, DA8; A4, A5, A10, A19, A20 |
| REQ-IF-001 | Ở các kênh AW, W, AR, `valid` đã lên **PHẢI** giữ tới `ready` và payload **PHẢI** ổn định; tối đa một giao dịch đang bay; trường cố định: `len = 0`, `size = 2`, INCR, ID 0, `prot = 0`, `wlast = 1`. | REF-002 | Mọi cấu hình | Monitor ở mọi test, TEST-DA11 |
| REQ-IF-002 | Phản hồi DMI **PHẢI** đến đúng một lần cho mỗi yêu cầu, giữ tới `dmi_resp_ready_i`, `resp = 0`. | D109 | Mọi cấu hình | Trình lái DMI của mọi test (resp_ready ngẫu nhiên ở DA5, DA11) |
| REQ-RST-001 | Mọi thanh ghi **PHẢI** dùng reset nguồn `rst_ni`, nên `ndmreset` không reset cầu. | D88 | Mọi cấu hình | TEST-TJ2 (nạp tiếp sau ndmreset) |
| REQ-RST-002 | Khi `rst_sys_ni = 0`: các `valid`/`ready` AXI **PHẢI** bằng 0; giao dịch đang bay **PHẢI** bị hủy với `sberror = 7` và `sbbusy` về 0. | D109 | Mọi cấu hình | TEST-DA10; A7, A16 |
| REQ-CFG-001 | `IdWidth` ngoài 1..8 hoặc `AbitsWidth ≠ 7` **PHẢI** bị từ chối lúc elaborate. | D109 | – | Cấu hình `bad_id0` (`_expect: elab_fail`) |
| REQ-PPA-001 | Trên FPGA cầu **PHẢI** đạt timing ở clk_sys 40 MHz (D106) trong SoC. | D106 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-ID4 | FEAT-001…005 | – | ID 4 bit | Cấu hình SoC (crossbar `IdWidth = 4`) | Mô phỏng Icarus + Verilator, mutation |
| CFG-ID1 | FEAT-001…005 | – | ID 1 bit | Biên dưới | Mô phỏng |
| CFG-BAD-ID0 | – | – | ID 0 bit | Tham số sai | Phải lỗi elaborate (REQ-CFG-001) |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Thanh ghi DMI | Giải mã địa chỉ DMI, đọc/ghi `dmcontrol`, `dmstatus`, `sbcs`, `sbaddress0`, `sbdata0`; phản hồi DMI một chu kỳ sau; xung `ndmreset` | DMI, `ndmreset_o` | CLK-SYS / RST-POR | `dmactive_q`, các trường `sbcs`, `addr_q`, `data_q`, `resp_*_q` |
| FSM bus | `StIdle`, `StWrite`, `StWaitB`, `StRead`; kiểm cỡ và căn lề lúc khởi động; ánh xạ lỗi; hủy khi reset hệ thống | AXI4 | CLK-SYS / RST-POR, `rst_sys_ni` | `state_q`, `aw_done_q`, `w_done_q`, `ar_done_q` |

## Block diagram

![dmi_axi — vẽ cho đồ án từ rtl/dmi_axi/dmi_axi.sv (nguồn docs/ip/dmi_axi/dmi_axi_block.dgm.yml)](dmi_axi_block.svg){width=83%}

## Giao dịch và luồng dữ liệu

1. Yêu cầu DMI được nhận khi không còn phản hồi chờ (`dmi_req_ready_o = !resp_valid_q`). Phản hồi (dữ liệu đọc của thanh ghi tại thời điểm yêu cầu) có ở chu kỳ sau.
2. Ghi `sbdata0` (rảnh, không lỗi): chốt dữ liệu, kiểm `sbaccess` rồi căn lề, sang `StWrite`: phát AW và W độc lập tới khi cả hai được nhận, sang `StWaitB`, chờ B; B OKAY → tự tăng (nếu bật); B lỗi → `sberror`.
3. Ghi `sbaddress0` (rảnh): chốt địa chỉ; nếu `sbreadonaddr` và không lỗi → `StRead`: phát AR, chờ R; R OKAY → chốt `sbdata0`, tự tăng; R lỗi → `sberror`.
4. Đọc `sbdata0`: trả `data_q`; nếu `sbreadondata` và rảnh, không lỗi → `StRead` như bước 3.
5. Nạp liên tiếp (công cụ PC): `sbcs = sbaccess32 | sbautoincrement`, ghi `sbaddress0`, rồi mỗi word một lần quét ghi `sbdata0`.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Tối đa một giao dịch bus đang bay; không đọc và ghi cùng lúc | Monitor DV |
| INV-002 | `rst_sys_ni = 0` ⇒ mọi `valid`/`ready` AXI của cầu bằng 0 | Monitor DV; A16 |
| INV-003 | `sberror ≠ 0` hoặc `sbbusyerror = 1` ⇒ không có giao dịch mới | TEST-DA7, DA8; A10 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-DMI | DMI valid/ready của `sysdbg_dtm` (địa chỉ 7 bit, dữ liệu 32 bit, op 2 bit) | Slave | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-AXI | AXI4 master 32 bit, giao dịch đơn | Master | Ra/vào | CLK-SYS | Bắt buộc | Mọi |
| IF-RST | `ndmreset_o` tới SYSCTRL, `rst_sys_ni` từ SYSCTRL | – | Ra/vào | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/dmi_axi/dmi_axi.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | clk_sys | – | Clock | – | – | Mọi |
| `rst_ni` | vào | 1 | Reset nguồn (`rst_por_ni`), bất đồng bộ mức thấp | – | Reset | – | – | Mọi |
| `rst_sys_ni` | vào | 1 | Reset hệ thống (`rst_sys_no` của SYSCTRL), đồng bộ clk_sys | CLK-SYS | Điều khiển | – | Mức | Mọi |
| `dmi_req_valid_i`, `dmi_req_addr_i`, `dmi_req_data_i`, `dmi_req_op_i` | vào | 1, 7, 32, 2 | Yêu cầu DMI | CLK-SYS | Dữ liệu | – | Lấy mẫu khi `valid && ready` | Mọi |
| `dmi_req_ready_o` | ra | 1 | Nhận yêu cầu | CLK-SYS | Điều khiển | 1 | `!resp_valid_q` | Mọi |
| `dmi_resp_valid_o`, `dmi_resp_data_o`, `dmi_resp_resp_o` | ra | 1, 32, 2 | Phản hồi DMI (`resp` luôn 0) | CLK-SYS | Dữ liệu | 0 | Thanh ghi | Mọi |
| `dmi_resp_ready_i` | vào | 1 | Bên nhận sẵn sàng | CLK-SYS | Điều khiển | – | – | Mọi |
| `ndmreset_o` | ra | 1 | Xung yêu cầu reset hệ thống | CLK-SYS | Điều khiển | 0 | Thanh ghi, 1 chu kỳ | Mọi |
| `m_aw*`, `m_w*`, `m_b*`, `m_ar*`, `m_r*` | vào/ra | AXI4, ID `IdWidth` | Cổng AXI master (không có `bid`, `rid`, `rlast`: một giao dịch, `len = 0`; không có `lock`, `cache`: nối hằng ở `top_fpga`) | CLK-SYS | Giao thức | `valid` = 0 | Cạnh lên | Mọi |

## Hành vi giao thức

- DMI: một yêu cầu mỗi lúc (sysdbg_dtm chờ phản hồi trước khi gửi yêu cầu kế); phản hồi đến một chu kỳ sau yêu cầu.
- AXI: `valid` sinh từ trạng thái FSM nên ổn định; `bready`/`rready` bằng 1 trong trạng thái chờ tương ứng; mọi `valid`/`ready` bị chặn khi `rst_sys_ni = 0`.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| DTM | Nối thẳng cổng `dmi_*` của `sysdbg_dtm` (`AbitsWidth = 7`); `dmi_rst_no` của DTM chưa dùng (TBD-001). | Đã chốt |
| Crossbar | Master M3 của `axi_xbar`; `xs_awlock[3]`, `xs_awcache[3]`, `xs_arlock[3]`, `xs_arcache[3]` nối 0 ở `top_fpga`. | Đã chốt |
| Reset | `rst_ni = rst_por_ni`; `rst_sys_ni = rst_sys_no` của SYSCTRL; `ndmreset_o` → `ndmreset_i` của SYSCTRL. | Đã chốt |
| Nạp chương trình | Trình tự của công cụ PC: `dmactive` → `CPU_CTRL.hold = 1` → `ndmreset` → ghi ảnh → `SCRATCH1` = entry, `SCRATCH0 = JTAG_HANDOFF` → `hold = 0` (BLK-BOOT-001). | Đã chốt (TEST-TJ2) |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 40 MHz (D106) | PLL của `chip_de0nano` | Một miền; CDC với TCK nằm trong `sysdbg_dtm` | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng ở IP | | | Mọi CDC TCK ↔ clk_sys nằm trong `sysdbg_dtm` (BLK-SYSDBG-001) | – |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-POR | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Mọi thanh ghi | Đồng bộ với CLK-SYS ở `chip_de0nano` | `StIdle`, `dmactive = 0`, `sbaccess = 2`, còn lại 0 |
| RST-SYS | `rst_sys_ni` | Tích cực mức thấp | Đồng bộ (mức) | Hủy giao dịch, chặn AXI | Theo SYSCTRL | – |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `IdWidth` | Độ rộng ID AXI | 4 | 1..8 | bit | Crossbar | Độ rộng `m_awid_o`, `m_arid_o` (giá trị luôn 0) |
| `AbitsWidth` | Độ rộng địa chỉ DMI | 7 | 7 | bit | `sysdbg_dtm` | Độ rộng `dmi_req_addr_i` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `sbaddress0` | 32 | Địa chỉ byte | Tự tăng 4 | Quấn modulo 2^32 |
| `sberror` | 3 | 0 không lỗi · 2 DECERR · 3 lệch · 4 cỡ · 7 khác | – | – |
| `bresp`/`rresp` | 2 | `2'b00`/`2'b01` OK · `2'b10` SLVERR · `2'b11` DECERR | Bit 1 = lỗi | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

| Trạng thái | Ý nghĩa | Chuyển tiếp |
|---|---|---|
| `StIdle` | Rảnh (`sbbusy = 0`) | Khởi động ghi → `StWrite`; khởi động đọc → `StRead` |
| `StWrite` | Phát AW + W | Cả hai đã được nhận → `StWaitB`; `rst_sys_ni = 0` → `StIdle` |
| `StWaitB` | Chờ B | B → `StIdle`; `rst_sys_ni = 0` → `StIdle` |
| `StRead` | Phát AR, chờ R | R → `StIdle`; `rst_sys_ni = 0` → `StIdle` |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Ghi bus | Ghi `sbdata0`, rảnh, không lỗi | AW + W, B | RAM/thanh ghi cập nhật; tự tăng | ≥ 3 chu kỳ + độ trễ slave |
| OP-002 Đọc bus | Ghi `sbaddress0` (`sbreadonaddr`) hoặc đọc `sbdata0` (`sbreadondata`) | AR, R | `sbdata0` cập nhật; tự tăng | ≥ 2 chu kỳ + độ trễ slave |
| OP-003 Reset hệ thống | Ghi `dmcontrol = 3` | Xung `ndmreset_o` | SYSCTRL reset hệ thống, cầu giữ nguyên | 1 chu kỳ |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Ghi với slave không wait state | `dmi_req_*`, `m_aw*`, `m_w*`, `m_b*` | TBD-002 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Không có phân xử và đệm. Thông lượng bị giới hạn bởi phía PC: mỗi word cần một lần quét DR 41 bit qua `quartus_stp`; giao dịch AXI xong trong vài chu kỳ clk_sys, nhanh hơn nhiều so với một lần quét.

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài các thanh ghi.

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Thanh ghi DMI viết tay trong `rtl/dmi_axi/dmi_axi.sv` theo REF-001 (bảng dưới). Bit không liệt kê đọc 0, ghi bỏ qua.

| Địa chỉ DMI | Tên | Bit | Trường | Truy cập | Reset | Ghi chú |
|---|---|---|---|---|---|---|
| 0x10 | `dmcontrol` | 0 | `dmactive` | RW | 0 | 0 giữ SBA ở reset |
| 0x10 | `dmcontrol` | 1 | `ndmreset` | W (đọc 0) | 0 | Xung 1 chu kỳ khi ghi cùng `dmactive = 1` (D92) |
| 0x11 | `dmstatus` | 7 | `authenticated` | R | 1 | – |
| 0x11 | `dmstatus` | 3:0 | `version` | R | 2 | Spec 0.13 |
| 0x38 | `sbcs` | 31:29 | `sbversion` | R | 1 | – |
| 0x38 | `sbcs` | 22 | `sbbusyerror` | R/W1C | 0 | – |
| 0x38 | `sbcs` | 21 | `sbbusy` | R | 0 | – |
| 0x38 | `sbcs` | 20 | `sbreadonaddr` | RW | 0 | – |
| 0x38 | `sbcs` | 19:17 | `sbaccess` | RW | 2 | Chỉ 2 hợp lệ |
| 0x38 | `sbcs` | 16 | `sbautoincrement` | RW | 0 | – |
| 0x38 | `sbcs` | 15 | `sbreadondata` | RW | 0 | – |
| 0x38 | `sbcs` | 14:12 | `sberror` | R/W1C | 0 | – |
| 0x38 | `sbcs` | 11:5 | `sbasize` | R | 32 | – |
| 0x38 | `sbcs` | 4:0 | `sbaccess128…8` | R | `5'b00100` | Chỉ 32 bit |
| 0x39 | `sbaddress0` | 31:0 | `address` | RW | 0 | – |
| 0x3C | `sbdata0` | 31:0 | `data` | RW | 0 | – |

## Trình tự lập trình

- Đọc một word: `sbcs = sbaccess32 | sbreadonaddr`; ghi `sbaddress0`; đọc `sbdata0`; đọc `sbcs` kiểm `sberror`.
- Ghi khối: `sbcs = sbaccess32 | sbautoincrement`; ghi `sbaddress0`; ghi `sbdata0` lần lượt từng word; đọc `sbcs` kiểm lỗi.
- Đọc khối: `sbcs = sbaccess32 | sbreadonaddr | sbreadondata | sbautoincrement`; ghi `sbaddress0`; đọc `sbdata0` lần lượt; trước lần đọc cuối tắt `sbreadondata` để không đọc thừa.
- Xóa lỗi: ghi `sbcs` với bit 22 và bit 14:12 bằng 1.

## Kết nối thanh ghi với thiết kế

`sbcs` điều khiển FSM bus; `dmactive = 0` ép mọi trường SBA về giá trị reset mỗi chu kỳ; `ndmreset` là xung một chu kỳ ra `ndmreset_o`.

## Hành vi truy cập bus

Mọi truy cập DMI hoàn tất (resp = 0) kể cả khi bị bỏ qua; lỗi chỉ hiện ở `sbcs`.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | `sbaccess ≠ 2` khi khởi động | `sberror = 4`, không phát bus | Không | W1C | 0 |
| ERR-002 | Địa chỉ lệch | `sberror = 3`, không phát bus | Không | W1C | 0 |
| ERR-003 | DECERR | `sberror = 2` | Không | W1C | 0 |
| ERR-004 | SLVERR hoặc hủy do reset hệ thống | `sberror = 7` | Không | W1C | 0 |
| ERR-005 | Truy cập khi bận | `sbbusyerror = 1` | Không | W1C | 0 |
| ERR-006 | Slave không trả B/R | Cầu bận mãi (không timeout) | Không | `ndmreset` hủy giao dịch (REQ-RST-002) | – |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE22F17C6, trong toàn SoC `chip_de0nano` (cấu hình `soc_40_dev`, clk_sys 40 MHz). Nguồn: `results/syn_fpga/soc_summary.csv`, `results/syn_fpga/soc_40_dev_hier.txt`, script `fpga/de0-nano/synth_soc/run.sh`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Timing trong SoC | Slack ≥ 0 ở 40 MHz | Slow 85C | Quartus STA | Fmax 47,1 MHz, slack 3,770 ns (`soc_summary.csv`) | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit (hier) | 221 LC, 116 FF (`soc_40_dev_hier.txt`) | Mục tiêu |
| PPA-003 | Thời gian nạp 16 KB | Vài giây | Board, `quartus_stp` | `jtag_tool.py load` | Đo 4 872 byte trong 0,45 s trên board (`results/board/`); 16 KB chưa đo | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). FSM hai process (`_d`/`_q`). `make lint IP=dmi_axi` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `dmi_axi` | Toàn bộ cầu | `top_fpga` (`u_dmi_axi`) | CLK-SYS / RST-POR | IF-DMI, IF-AXI, IF-RST |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Trình lái DMI tự viết và `AxiRam` của `cocotbext-axi` (D96) qua wrapper `dv/dmi_axi/dmi_axi_tb.sv` (cổng DMI rời, `inject_resp` ép mã BRESP/RRESP). Kỳ vọng lấy từ REF-001 và mô hình Python `SbaModel` viết độc lập với RTL. Monitor chạy ở mọi test (REQ-IF-001, INV-001, INV-002). Mức SoC: `dv/top_fpga/test_jtag.py` quét JTAG thật qua `sysdbg_dtm` vào `top_fpga` (Ibex, crossbar, SYSCTRL, bootloader thật).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-DA1 | REQ-FUNC-001 | `test_da1_reset_dmactive` | Giá trị reset; `dmactive = 0` khóa và xóa SBA | Có định hướng | id4, id1 |
| TEST-DA2 | REQ-FUNC-003, 005 | `test_da2_single_rw`: 20 ghi/đọc ngẫu nhiên | Đúng dữ liệu; không tự tăng khi tắt | Ngẫu nhiên | id4, id1 |
| TEST-DA3 | REQ-FUNC-003, 004 | `test_da3_readonaddr` | Đọc chỉ khi `sbreadonaddr = 1` | Có định hướng | id4, id1 |
| TEST-DA4 | REQ-FUNC-004, 005 | `test_da4_readondata_autoinc`: 24 word | Đúng chuỗi; n + 1 lần đọc bus | Có định hướng | id4, id1 |
| TEST-DA5 | REQ-FUNC-003, 005, REQ-IF-002 | `test_da5_write_autoinc`: 32 word, `resp_ready` ngẫu nhiên | RAM đúng; địa chỉ cuối đúng | Ngẫu nhiên | id4, id1 |
| TEST-DA6 | REQ-FUNC-006 | `test_da6_size_align_errors` | `sberror` 4 và 3; không phát bus | Biên | id4, id1 |
| TEST-DA7 | REQ-FUNC-005, 007, 008 | `test_da7_bus_errors`: DECERR, SLVERR cho đọc/ghi | Mã đúng; dính; w1c; chặn | Có định hướng | id4, id1 |
| TEST-DA8 | REQ-FUNC-008 | `test_da8_busyerror`: slave dừng, từng loại truy cập khi bận | `sbbusyerror`; lệnh bị bỏ qua; w1c | Có định hướng | id4, id1 |
| TEST-DA9 | REQ-FUNC-002 | `test_da9_ndmreset_pulse` | Đúng 1 chu kỳ; không phát khi `dmactive = 0` | Có định hướng | id4, id1 |
| TEST-DA10 | REQ-RST-002 | `test_da10_sys_reset_abort`: ghi và đọc | `sberror = 7`, hết bận, AXI im lặng | Có định hướng | id4, id1 |
| TEST-DA11 | Mọi REQ-FUNC, REQ-IF-001 | `test_da11_random_soak`: 400 lệnh ngẫu nhiên, pause 30% | Khớp `SbaModel` từng bước | Ngẫu nhiên | id4, id1 |
| TEST-TJ1 | REQ-FUNC-003, 007 (tích hợp) | `test_tj1_idcode_and_bus` | IDCODE, SYSCTRL ID, SRAM, DECERR (2), SLVERR (7) | Tích hợp | top_fpga n1 |
| TEST-TJ2 | REQ-FUNC-002, REQ-RST-001 (tích hợp) | `test_tj2_load_selftest` | UART in `reset: dm`, `jtag`, `SELFTEST PASS` | Tích hợp | top_fpga n1 |

## Mô hình tham chiếu và vector chính thức

`SbaModel` (trong `test_dmi_axi.py`) và `AxiRam`. Không có vector chính thức cho SBA.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA/formal (TBD-004); bất biến kiểm trong monitor DV; chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/dmi_axi/dmi_axi_mutants.yml`; chạy `make mutate IP=dmi_axi` (cấu hình id4). A0 là mutant đối chứng không đổi gì, phải báo LỌT. Kết quả ở mục Kết quả.

| Mã | Lỗi cài vào |
|---|---|
| A0 | Đối chứng: không đổi gì |
| A1 | Ghi không tự tăng địa chỉ |
| A2 | Đọc tự tăng sai bước (8) |
| A3 | Đảo mã lỗi DECERR/SLVERR |
| A4 | `sberror` không còn w1c |
| A5 | Ghi `sbdata0` khi bận không đặt `sbbusyerror` |
| A6 | `ndmreset` thành mức |
| A7 | Không hủy giao dịch khi reset hệ thống |
| A8 | `sbreadondata` không phát đọc |
| A9 | `wstrb` sai |
| A10 | Lỗi dính không chặn giao dịch mới |
| A11 | W phát lặp |
| A12 | Không kiểm cỡ truy cập |
| A13 | Không kiểm căn lề |
| A14 | `sbreadonaddr` kiểm căn lề theo địa chỉ cũ |
| A15 | `dmactive = 0` không đưa SBA về reset |
| A16 | AW `valid` không bị chặn khi reset hệ thống |
| A17 | Bỏ qua lỗi của kênh R |
| A18 | `dmstatus` sai |
| A19 | Ghi `sbaddress0` khi bận vẫn đổi địa chỉ |
| A20 | Đọc `sbdata0` khi bận không đặt `sbbusyerror` |

## Kết quả

Chạy ngày 2026-12-22 trên commit `85ddc90-dirty`, Verilator 5.054, Icarus 13.0.

| Lượt | Cấu hình | Kết quả | Nguồn |
|---|---|---|---|
| `make sim IP=dmi_axi SUITE=full` (Icarus, Verilator) | id4, id1 | 11/11 test PASS mỗi cấu hình | `results/sim/dmi_axi/summary.csv` |
| Như trên | bad_id0 | Bị từ chối lúc elaborate (đúng mong đợi) | `results/sim/dmi_axi/summary.csv` |
| `make mutate IP=dmi_axi` | id4 | A0 LỌT (đúng); A1…A20 bị bắt (20/20) | log lượt chạy, không ghi vào `results/` |
| `make sim IP=top_fpga SUITE=full` (TEST-TJ1, TJ2) | n1 | 2/2 PASS | `results/sim/top_fpga/summary.csv` |
| `make lint IP=dmi_axi` | – | Sạch | – |
| Tổng hợp `soc_40_dev` (PPA-001) | SoC, EP4CE22F17C6 | Fmax 47,1 MHz, slack setup 3,770 ns ở 40 MHz | `results/syn_fpga/soc_summary.csv` |
| Diện tích (PPA-002) | SoC | `dmi_axi` 221 LC, 116 FF (`sysdbg_dtm` 237 LC, 203 FF) | `results/syn_fpga/soc_40_dev_hier.txt` |
| Chạy trên board DE0-Nano | `soc_40_dev` | `jtag_tool.py` đọc IDCODE, SYSCTRL, nạp selftest → `SELFTEST PASS` | `results/board/de0nano_jtag_selftest_2026-12-22.txt` |

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97) |
| Quan sát khi bring-up | Chính IP này là đường quan sát của SoC trên DE0-Nano |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | PLL | Sinh ra | 25 ns (40 MHz, D106) | `derive_clock_uncertainty` | Bất đồng bộ với `altera_reserved_tck` | `fpga/de0-nano/synth_soc/<tên>.sdc` (sinh bởi `run.sh`) |

## Ngân sách timing giao tiếp

Mọi ngõ ra là thanh ghi trừ `valid`/`ready` AXI (từ trạng thái AND `rst_sys_ni`, đều là thanh ghi) và `dmi_req_ready_o` (từ thanh ghi). Không có đường tổ hợp xuyên cầu.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có ở IP | | | | | | | Nhóm clock bất đồng bộ TCK/clk_sys thuộc về `sysdbg_dtm` |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Thuần LUT và thanh ghi |
| ASIC | Hoãn (D97) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Không có xác thực JTAG: truy cập vật lý = toàn quyền bus. Chấp nhận cho FPGA bring-up; ASIC cần khóa JTAG (hoãn, `notes/asic_deferred.md`) | TBD-003 |
| Độ tin cậy | Lỗi bus báo về PC qua `sberror`; treo slave khôi phục bằng `ndmreset` | REQ-FUNC-007, REQ-RST-002 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `rd_value`, khối `!dmactive_q` | TEST-DA1; A15, A18 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-002 | `ndmreset_d` | TEST-DA9, TJ2; A6 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-003 | `AddrSbdata0`, `AddrSbaddress0`, FSM | TEST-DA2, DA3; A9, A11, A14 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-004 | đọc `sbdata0` | TEST-DA3, DA4; A8 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-005 | tự tăng trong `StWaitB`, `StRead` | TEST-DA2, DA4, DA5, DA7; A1, A2 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-006 | kiểm khởi động | TEST-DA6; A12, A13, A14 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-007 | `resp_to_err` | TEST-DA7, TJ1; A3, A17 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-FUNC-008 | `can_start`, nhánh `busy` | TEST-DA7, DA8; A4, A5, A10, A19, A20 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-IF-001 | cổng AXI | Monitor, TEST-DA11 | Mô phỏng | Mọi | PASS (mô phỏng) |
| REQ-IF-002 | phản hồi DMI | Trình lái DMI | Mô phỏng | Mọi | PASS (mô phỏng) |
| REQ-RST-001 | `p_regs` (`rst_ni`) | TEST-TJ2 | Mô phỏng mức SoC | top_fpga | PASS (TEST-TJ2) |
| REQ-RST-002 | khối `!rst_sys_ni` | TEST-DA10; A7, A16 | Mô phỏng, mutation | Mọi | PASS; mutant liên quan bị bắt |
| REQ-CFG-001 | `g_bad_id_width`, `g_bad_abits` | `bad_id0` | Elaborate | – | PASS (bad_id0) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | SoC | PASS: slack 3,770 ns |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | `sysdbg_dtm` gửi một yêu cầu DMI mỗi lúc | `dmi_req_ready_o` đơn giản | Đã chốt |
| ASM-002 | Giả định | PC không ghi `sbcs` khi `sbbusy = 1` (REF-001: hành vi không xác định) | Không cần chặn | Đã chốt |
| D80 | Quyết định | Cầu JTAG → AXI thay Debug Module | Lý do tồn tại của IP | Đã chốt |
| D92 | Quyết định | `ndmreset` là xung tự xóa | Sai khác REF-001 | Đã chốt |
| D108 | Quyết định | Đường nạp và quan sát trên DE0-Nano | Bối cảnh sử dụng | Đã chốt |
| D109 | Quyết định | Tập con SBA, chỉ 32 bit, console SRAM | Bản đồ thanh ghi | Đã chốt |
| D110 | Quyết định | Khóa `fpga_rtl`/`fpga_sim` cho file chỉ-FPGA | Tích hợp `sld_virtual_jtag` | Đã chốt |
| TBD-001 | Chưa quyết | Dùng `dmi_rst_no` của DTM (dmihardreset) để hủy giao dịch | Khôi phục từ PC | Sau lần chạy board đầu |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | Xác thực/khóa JTAG | Bảo mật | ASIC (hoãn) |
| TBD-004 | Chưa quyết | SVA/formal cho cầu | Kiểm chứng | Nếu cần |
| TBD-005 | Chưa quyết | Timeout bus | Chống treo | Sau lần chạy board đầu |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| DMI | Debug Module Interface: bus thanh ghi giữa DTM và Debug Module (REF-001 §6.1.5) |
| DTM | Debug Transport Module: lớp JTAG của debug RISC-V (`sysdbg_dtm`) |
| SBA | System Bus Access: phần Debug Module đọc/ghi bus hệ thống (REF-001 §3.10, §3.12.18) |
| w1c | Write-1-to-clear: ghi 1 để xóa bit |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D80, D92, D108, D109, D110 trong `notes/decisions.md`.
