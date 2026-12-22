---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "obi_axi_bridge"
subtitle: "Cầu OBI của Ibex sang AXI4 master, giao dịch đơn"
doc_id: "BLK-OBIAXI-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "obi_axi_bridge"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/obi_axi_bridge/obi_axi_bridge.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho cầu OBI→AXI (D84)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `obi_axi_bridge`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-OB*` test của bench `bridge` · `O*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

Ibex nói OBI (giao diện bộ nhớ riêng của lowRISC) trên hai cổng: cổng lệnh (chỉ đọc) và cổng dữ liệu. Crossbar của SoC nói AXI4. `obi_axi_bridge` biến mỗi giao dịch OBI thành một giao dịch AXI4 đơn 32 bit và trả phản hồi về Ibex. Dùng hai bản trong `ibex_wrapper` (D84).

Hành vi quan sát được:

- Cấp `gnt_o` cho yêu cầu khi cầu rảnh; tối đa **một** giao dịch outstanding.
- Đọc: một AR (`len = 0`, `size = 2`, INCR), phản hồi OBI ngay khi R bắt tay: `rvalid_o = 1` một cycle, `rdata_o` từ R, `err_o = (rresp ≠ OKAY)`.
- Ghi: AW và W (độc lập nhau, `wstrb = be_i`, `wlast = 1`), phản hồi khi B bắt tay: `rvalid_o = 1`, `err_o = (bresp ≠ OKAY)`.
- ID AXI cố định `AxiId`; `AxProt` cố định (`3'b100` cho cổng lệnh, `3'b000` cho cổng dữ liệu).

**Bao gồm:** FSM, chốt giao dịch, ánh xạ phản hồi. **Không bao gồm:** nhiều giao dịch outstanding, burst, độ rộng khác 32 bit, ECC/`*_intg` của Ibex (nối ở `ibex_wrapper`), exclusive.

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7); thuần logic và thanh ghi |
| Chế độ hoạt động và tải | Một giao dịch mỗi lúc; Ibex ở 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | `AxProt` cố định theo cổng; cầu không kiểm quyền |
| Phụ thuộc bên ngoài | Không |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | OBI đọc → AXI AR/R | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | OBI ghi → AXI AW/W/B với `be` → `wstrb` | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | Lỗi AXI → `err_o` | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-004 | Một giao dịch outstanding, `gnt` chỉ khi rảnh | Bắt buộc | Luôn có | REQ-FUNC-004 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Ibex nạp lệnh từ SRAM/BootROM qua crossbar | Chuyển yêu cầu đọc, trả dữ liệu đúng | 1 word | CPU chạy sai lệnh | REQ-FUNC-001 | D84 |
| FEAT-002 | Ibex ghi dữ liệu, thanh ghi ngoại vi | Ghi đúng byte | `be` 0001…1111 | Ghi sai byte lân cận | REQ-FUNC-002 | D84 |
| FEAT-003 | Truy cập địa chỉ trống hoặc ngoại vi báo lỗi | Ibex nhận ngoại lệ bus | `err_o` | CPU không biết lỗi, tiếp tục với dữ liệu sai | REQ-FUNC-003 | D84, D93 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | `vendor/ibex/SPEC.md` và `vendor/ibex/doc` (giao diện bộ nhớ của Ibex) | Giao thức `req`/`gnt`/`rvalid`/`err` của cổng lệnh và dữ liệu | Không có chuẩn OBI chính thức được tải; hành vi dựa trên tài liệu Ibex; đối chiếu từng điều khoản: TBD-003 |
| REF-002 | ARM IHI 0022 (AMBA AXI) | Quy tắc bắt tay AXI | Như `axi_xbar` |

## Nguồn sự thật và xử lý mâu thuẫn

1. Giao thức Ibex và AXI quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D84) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/obi_axi_bridge/obi_axi_bridge.yml` (D24).
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| Giao diện bộ nhớ Ibex (kiểu OBI) | Theo `vendor/ibex` | Slave | `req`, `gnt`, `rvalid`, `rdata`, `err`, `we`, `be`, `wdata` | Chỉ một giao dịch outstanding (Ibex chấp nhận `gnt` chậm) |
| AMBA AXI4 | Subset | Master | Giao dịch đơn | Không burst, không exclusive |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Với yêu cầu đọc, cầu **PHẢI** phát đúng một AR với `araddr = addr_i`, `arlen = 0`, `arsize = 2`, INCR, `arid = AxiId`, `arprot = AxProt`, và trả `rdata_o` bằng dữ liệu R trong đúng cycle R bắt tay, `rvalid_o = 1` một cycle. | D84 | Mọi cấu hình | Mô phỏng: TEST-OB1, OB7; mutant O6, O8, O9, O12 |
| REQ-FUNC-002 | Với yêu cầu ghi, cầu **PHẢI** phát đúng một AW (`awaddr = addr_i`, `awlen = 0`, `awsize = 2`, INCR, `awid = AxiId`, `awprot = AxProt`) và một W (`wdata = wdata_i`, `wstrb = be_i`, `wlast = 1`), AW và W được nhận độc lập nhau, và trả `rvalid_o = 1` một cycle khi B bắt tay. | D84 | Mọi cấu hình | Mô phỏng: TEST-OB1, OB2, OB5, OB7; mutant O2, O5, O7, O10, O11, O13 |
| REQ-FUNC-003 | `err_o` **PHẢI** bằng 1 trong cycle `rvalid_o` khi `rresp` (đọc) hoặc `bresp` (ghi) khác `OKAY`, và bằng 0 trong mọi trường hợp khác. | D84 | Mọi cấu hình | Mô phỏng: TEST-OB3; mutant O3, O4 |
| REQ-FUNC-004 | `gnt_o` **PHẢI** chỉ lên khi `req_i = 1` và không có giao dịch outstanding; `rvalid_o` **PHẢI** chỉ lên khi có giao dịch outstanding và **PHẢI** không lên cùng cycle với `gnt_o` của chính giao dịch đó; số `rvalid_o` **PHẢI** bằng số `gnt_o`. | D84, REF-001 | Mọi cấu hình | Mô phỏng: monitor bất biến ở mọi test, TEST-OB4; mutant O1 |
| REQ-IF-001 | Ở các kênh AW, W, AR, `valid` đã lên **PHẢI** giữ tới `ready` và payload **PHẢI** ổn định. | REF-002 | Mọi cấu hình | Mô phỏng: monitor ở mọi test, TEST-OB5 (pause AXI) |
| REQ-RST-001 | Sau `rst_ni` về 0, cầu **PHẢI** về rảnh: không `valid` AXI, không `rvalid_o`; giao dịch đang dở bị bỏ; nhận giao dịch mới ngay sau khi nhả reset. | D22, D87 | Mọi cấu hình | Mô phỏng: TEST-OB6 |
| REQ-PPA-001 | Trên FPGA cầu **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-ID4 | FEAT-001…004 | – | ID 4 bit | Cấu hình SoC | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-ID8 | FEAT-001…004 | – | ID 8 bit | Biên trên của crossbar | Mô phỏng |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Chốt và FSM | `StIdle`, `StRead`, `StWrite`; chốt địa chỉ, dữ liệu, `be`; theo dõi `aw_done`, `w_done`, `ar_done` | OBI, AXI | CLK-SYS / RST-SYS | `state_q`, `addr_q`, `wdata_q`, `be_q`, `*_done_q` |

## Block diagram

![obi_axi_bridge — vẽ cho đồ án từ rtl/obi_axi_bridge/obi_axi_bridge.sv (nguồn docs/ip/obi_axi_bridge/obi_axi_bridge_block.dgm.yml)](obi_axi_bridge_block.svg){width=72%}

## Giao dịch và luồng dữ liệu

1. `StIdle`: `gnt_o = req_i`. Khi `req_i`, cầu chốt `addr_i`, `wdata_i`, `be_i` và chuyển sang `StRead` (nếu `we_i = 0`) hoặc `StWrite`.
2. `StRead`: phát AR tới khi `arready`; chờ R; khi R bắt tay: `rvalid_o = 1`, `rdata_o`, `err_o`, về `StIdle`.
3. `StWrite`: phát AW và W (mỗi kênh tới khi được nhận); chờ B; khi B bắt tay: `rvalid_o = 1`, `err_o`, về `StIdle`.

Vì phản hồi chỉ xuất hiện sau khi AXI hoàn tất, nó không bao giờ cùng cycle với `gnt_o` (AR/AW ít nhất một cycle sau `gnt_o`).

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Tối đa một giao dịch outstanding | Monitor DV; mutant O1 |
| INV-002 | `rvalid_o` ⇒ có outstanding | Monitor DV |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-OBI | Giao diện bộ nhớ Ibex | Slave | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-AXI | AXI4 master 32 bit, giao dịch đơn | Master | Ra/vào | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/obi_axi_bridge/obi_axi_bridge.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i`, `rst_ni` | vào | 1 | Clock; reset bất đồng bộ mức thấp (`rst_cpu_no`) | – | Clock/Reset | – | – | Mọi |
| `req_i` | vào | 1 | Yêu cầu OBI | CLK-SYS | Điều khiển | 0 | Tổ hợp tới `gnt_o` | Mọi |
| `gnt_o` | ra | 1 | Cấp yêu cầu | CLK-SYS | Điều khiển | 0 | Tổ hợp (`req_i` và rảnh) | Mọi |
| `addr_i`, `we_i`, `be_i`, `wdata_i` | vào | 32, 1, 4, 32 | Địa chỉ, ghi, byte enable, dữ liệu | CLK-SYS | Dữ liệu | – | Chốt lúc `gnt_o` | Mọi |
| `rvalid_o`, `rdata_o`, `err_o` | ra | 1, 32, 1 | Phản hồi OBI | CLK-SYS | Dữ liệu | 0 | Tổ hợp khi R/B bắt tay | Mọi |
| `m_aw*`, `m_w*`, `m_b*`, `m_ar*`, `m_r*` | vào/ra | AXI4, ID `IdWidth` | Cổng AXI master (không có `rid`, `bid`, `rlast`: cầu một outstanding nên bỏ qua) | CLK-SYS | Giao thức | `valid` = 0 | Cạnh lên | Mọi |

## Hành vi giao thức

- OBI: `gnt_o` tổ hợp từ `req_i` (Ibex cho phép); `rvalid_o` một cycle khi R/B bắt tay.
- AXI: `m_awvalid_o`, `m_wvalid_o`, `m_arvalid_o` từ trạng thái FSM nên ổn định; `m_rready_o`, `m_bready_o` bằng 1 trong trạng thái chờ tương ứng.
- Cầu bỏ qua `rid`, `bid`, `rlast` (một outstanding, `len = 0`).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Ibex | Cổng lệnh **PHẢI** nối `we_i = 0` (chỉ đọc) và `AxProt = 3'b100`; cổng dữ liệu `AxProt = 3'b000`. | Đã chốt |
| Crossbar | Mỗi bản của cầu nối một master của `axi_xbar` (M0 lệnh, M1 dữ liệu); `AxiId` tùy ý (crossbar gắn chỉ số master). | Đã chốt |
| Lỗi | `err_o` nối `instr_err_i` / `data_err_i` của Ibex. | Đã chốt |
| Reset | Dùng `rst_cpu_no` của SYSCTRL (D87) cùng với Ibex. | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 của SoC | Một miền duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-CPU | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Mọi thanh ghi | Đồng bộ với CLK-SYS ở mức hệ thống | `StIdle`, mọi chốt 0 |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `IdWidth` | Độ rộng ID AXI | 4 | ≥ 1 | bit | – | Độ rộng `m_awid_o`, `m_arid_o` |
| `AxiId` | ID cố định | 0 | `IdWidth` bit | – | `IdWidth` | Giá trị `m_awid_o`, `m_arid_o` |
| `AxProt` | `AxPROT` cố định | `3'b000` | 3 bit | – | – | Giá trị `m_awprot_o`, `m_arprot_o` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `be_i` → `wstrb` | 4 | Một bit mỗi byte | – | – |
| `rresp`, `bresp` | 2 | `2'b00` OKAY; khác = lỗi | `err_o` = (khác `2'b00`) | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

| Trạng thái | Ý nghĩa | Chuyển tiếp |
|---|---|---|
| `StIdle` | Rảnh | `req_i` → (`we_i`) `StWrite` hoặc `StRead` |
| `StRead` | Phát AR, chờ R | R bắt tay → `StIdle` |
| `StWrite` | Phát AW + W, chờ B | B bắt tay → `StIdle` |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Đọc | `req_i`, `we_i = 0` | AR/R | `rvalid_o`, `rdata_o`, `err_o` | Phụ thuộc slave (≥ 2 cycle sau `gnt_o`) |
| OP-002 Ghi | `req_i`, `we_i = 1` | AW + W/B | `rvalid_o`, `err_o` | Phụ thuộc slave |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Đọc với slave không wait state | `req`, `gnt`, `m_ar*`, `m_r*`, `rvalid` | TBD-002 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Không có phân xử và đệm; một giao dịch mỗi lúc nên thông lượng tối đa một word mỗi (độ trễ AXI + 2) cycle. Đây là điểm nghẽn hiệu năng đã biết của CPU (TBD-001).

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài các thanh ghi chốt.

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Không áp dụng: IP không có thanh ghi.

## Trình tự lập trình

Không áp dụng.

## Kết nối thanh ghi với thiết kế

Không áp dụng.

## Hành vi truy cập bus

Không áp dụng.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | `rresp` hoặc `bresp` ≠ OKAY | `err_o = 1` cùng `rvalid_o` | Không | Ibex xử lý ngoại lệ | Không áp dụng |
| ERR-002 | Slave không trả R/B | Cầu kẹt, Ibex treo (không có timeout) | Không | Reset; timeout: TBD-004 | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh` (cấu hình `obi_axi_bridge`).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | **350,63 MHz** — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit | 118 LE / 74 FF, 0 M9K | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=obi_axi_bridge` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `obi_axi_bridge` | Toàn bộ cầu | Top (hai instance trong `ibex_wrapper`) | CLK-SYS / RST-CPU | IF-OBI, IF-AXI |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Trình lái OBI tự viết (`dv/obi_axi_bridge/test_obi_axi_bridge.py`) và `AxiRam` của `cocotbext-axi` (D96) qua wrapper `dv/obi_axi_bridge/obi_axi_bridge_tb.sv` (cổng OBI rời, `inject_err` ép `resp` lỗi). Một monitor bất biến chạy ở mọi test (REQ-FUNC-004, REQ-IF-001).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-OB1 | REQ-FUNC-001, 002 | `test_ob1_single_rw`: 30 ghi rồi đọc lại | Đúng dữ liệu, RAM chứa dữ liệu | Ngẫu nhiên | id4, id8 |
| TEST-OB2 | REQ-FUNC-002 | `test_ob2_byte_enables`: `be` 0001…1111 | Chỉ các byte bật bị ghi | Biên | id4, id8 |
| TEST-OB3 | REQ-FUNC-003 | `test_ob3_axi_error`: ép `resp` lỗi | `err_o = 1` cho ghi và đọc; sau đó 0 | Có định hướng | id4, id8 |
| TEST-OB4 | REQ-FUNC-004 | `test_ob4_back_to_back`: `req` giữ liên tục, 40 giao dịch | Số `gnt` = số `rvalid` = 40; đúng thứ tự | Có định hướng | id4, id8 |
| TEST-OB5 | REQ-IF-001, REQ-FUNC-002 | `test_ob5_slow_axi`: pause 50% mọi kênh AXI | Đúng dữ liệu; payload ổn định | Ngẫu nhiên | id4, id8 |
| TEST-OB6 | REQ-RST-001 | `test_ob6_reset_midflight`: reset khi AW chờ | Về rảnh; dùng lại được | Có định hướng | id4, id8 |
| TEST-OB7 | REQ-FUNC-001, 002 | `test_ob7_fixed_fields`: ID, `len`, `size`, `burst`, `prot`, `wlast`, địa chỉ | Đúng giá trị cố định | Có định hướng | id4, id8 |

## Mô hình tham chiếu và vector chính thức

`AxiRam` của `cocotbext-axi` và scoreboard Python. Không có vector chính thức cho cầu.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA/formal cho cầu (TBD-005); bất biến kiểm trong monitor DV; chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/obi_axi_bridge/obi_axi_bridge_mutants.yml`; chạy `make mutate IP=obi_axi_bridge` (cấu hình id4).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| O1 | `gnt` khi còn giao dịch outstanding | id4: 4/7 test FAIL |
| O2 | `wstrb` luôn 1111 | id4: 6/7 test FAIL |
| O3 | `err_o` không báo lỗi của R | id4: 5/7 test FAIL |
| O4 | `err_o` không báo lỗi của B | id4: 5/7 test FAIL |
| O5 | `awprot` không theo tham số | id4: 1/7 test FAIL |
| O6 | `arsize` sai | id4: 1/7 test FAIL |
| O7 | `wlast = 0` | id4: 7/7 test FAIL |
| O8 | Đảo hướng đọc/ghi | id4: 7/7 test FAIL |
| O9 | `rdata_o` luôn 0 | id4: 7/7 test FAIL |
| O10 | Ghi không báo `rvalid` | id4: 7/7 test FAIL |
| O11 | W phát lặp | id4: 7/7 test FAIL |
| O12 | Địa chỉ không được chốt | id4: 7/7 test FAIL |
| O13 | `awid` không theo tham số | id4: 1/7 test FAIL |

## Kết quả

Nguồn: `results/sim/obi_axi_bridge/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-15 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | bridge | Icarus 13.0 | id4, id8 (7 test mỗi cấu hình) | 7 × 2 | 0 |
| full | bridge | Verilator 5.054 | id4, id8 | 7 × 2 | 0 |
| mutation | bridge | Icarus 13.0 | id4 | 13/13 mutant bị bắt | 0 lọt |

Lint (`make lint IP=obi_axi_bridge`): sạch ở cả 4 bước. Chưa kiểm với Ibex thật (TBD-006): bằng chứng hiện có là mô hình OBI tự viết và monitor bất biến.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97) |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27) | `derive_clock_uncertainty` | Một nhóm | `fpga/de0-nano/synth_ip/<tên>.sdc` (sinh tự động) |

## Ngân sách timing giao tiếp

Phản hồi OBI (`rvalid_o`, `rdata_o`, `err_o`) là tổ hợp từ R/B của AXI; đường R → `rdata_o` → Ibex (và `rready` ngược lại qua crossbar) là đường tổ hợp xuyên cầu; bên tích hợp **PHẢI** tính vào ngân sách timing. `gnt_o` là tổ hợp từ `req_i`.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Thuần LUT và thanh ghi |
| ASIC | Hoãn (D97) |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Cầu không kiểm quyền; `AxProt` cố định chỉ để phân biệt cổng lệnh/dữ liệu | Không áp dụng |
| Độ tin cậy | Lỗi AXI được báo về Ibex qua `err_o`; không có timeout (ERR-002) | REQ-FUNC-003 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | FSM (`StRead`) | TEST-OB1, OB7; O6, O8, O9, O12 | Mô phỏng, mutation | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-FUNC-002 | FSM (`StWrite`) | TEST-OB1, OB2, OB5, OB7; O2, O5, O7, O10, O11, O13 | Mô phỏng, mutation | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-FUNC-003 | `err_o` | TEST-OB3; O3, O4 | Mô phỏng, mutation | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-FUNC-004 | `gnt_o`, `rvalid_o` | Monitor, TEST-OB4; O1 | Mô phỏng, mutation | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-IF-001 | cổng AXI | Monitor, TEST-OB5 | Mô phỏng | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-RST-001 | thanh ghi | TEST-OB6 | Mô phỏng | Mọi | PASS (`results/sim/obi_axi_bridge/summary.csv`) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | id4 | Đạt: 350,63 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Ibex chấp nhận `gnt` chậm và phản hồi theo thứ tự | Một outstanding đủ | Đã chốt; xác nhận khi chạy Ibex thật (TBD-006) |
| D84 | Quyết định | Cầu OBI→AXI tự viết | Lý do tồn tại của IP | Đã chốt |
| D87 | Quyết định | `rst_cpu_no` | Reset | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-001 | Chưa quyết | Hiệu năng (nhiều outstanding, pipeline hóa) | Tốc độ CPU | Sau lần chạy board đầu |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | Đối chiếu tài liệu giao diện bộ nhớ Ibex từng điều khoản | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-004 | Chưa quyết | Timeout khi slave không trả lời | Chống treo | Sau lần chạy board đầu |
| TBD-005 | Chưa quyết | SVA/formal cho cầu | Kiểm chứng | Nếu cần |
| TBD-006 | Chưa quyết | Kiểm với Ibex thật (chạy chương trình qua cầu) | Tích hợp | Khi có `ibex_wrapper` chạy được |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| OBI | Open Bus Interface: giao diện bộ nhớ `req`/`gnt`/`rvalid` mà Ibex dùng |
| Outstanding | Giao dịch đã được cấp `gnt` nhưng chưa có `rvalid` |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D84, D87, D97 trong `notes/decisions.md`.
