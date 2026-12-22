---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "axi_apb_bridge"
subtitle: "Cầu AXI4 slave sang APB4 requester, giao dịch đơn"
doc_id: "BLK-AXIAPB-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "axi_apb_bridge"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/axi_apb_bridge/axi_apb_bridge.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho cầu axi_apb_bridge (D95)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `axi_apb_bridge`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-BR*` test của bench `bridge` · `B*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`axi_apb_bridge` nhận giao dịch AXI4 đơn (một beat) từ crossbar và thực hiện nó thành một truy cập APB4. Khối dùng chung cho `apb_interconnect_wrapper` (mạng APB của các ngoại vi) và cho cổng thanh ghi của DMA (D95), nên mọi thanh ghi do `reggen` sinh (giao diện APB) truy cập được từ bus AXI.

Hành vi quan sát được:

- Ghi đơn: AW rồi W; APB ghi với `pstrb = wstrb`; trả B `OKAY` hoặc `SLVERR` (khi `pslverr`).
- Đọc đơn: APB đọc với `pstrb = 0`; trả một beat R với dữ liệu APB, `rlast = 1`, mã `OKAY` hoặc `SLVERR`.
- Burst (`len ≠ 0`): **không truy cập APB**. Ghi: nhận hết các beat W rồi trả B `SLVERR`; đọc: trả `len + 1` beat R dữ liệu 0 mã `SLVERR`, `rlast` ở beat cuối.
- Mỗi lúc chỉ một giao dịch; khi AW và AR cùng chờ thì luân phiên.

**Bao gồm:** FSM, chốt giao dịch, giao thức APB4 (setup, access, chờ `pready`). **Không bao gồm:** burst (từ chối), nhiều giao dịch outstanding, đệm, chuyển clock, giao dịch exclusive, độ rộng dữ liệu khác 32 bit. Địa chỉ APB bằng địa chỉ AXI nguyên (không dịch); việc chọn ngoại vi theo địa chỉ là của `apb_interconnect_wrapper`.

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7); thuần logic và thanh ghi |
| Chế độ hoạt động và tải | Truy cập thanh ghi từ CPU/DMA, thưa; 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | `pprot` chuyển từ `awprot`/`arprot`; khối không kiểm quyền |
| Phụ thuộc bên ngoài | `apb_pkg` (kiểu `apb_req_t`, `apb_rsp_t`) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Chuyển ghi AXI đơn thành ghi APB | Bắt buộc | Luôn có | REQ-FUNC-001, 002 |
| FEAT-002 | Chuyển đọc AXI đơn thành đọc APB | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-003 | Lỗi từ APB (`pslverr`) thành `SLVERR` | Bắt buộc | Luôn có | REQ-FUNC-004 |
| FEAT-004 | Burst bị từ chối bằng `SLVERR` | Bắt buộc | Luôn có | REQ-FUNC-005 |
| FEAT-005 | Luân phiên ghi và đọc | Bắt buộc | Luôn có | REQ-FUNC-006 |
| FEAT-006 | Chờ `pready` (wait state) | Bắt buộc | Luôn có | REQ-IF-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001, 002 | Firmware Ibex đọc/ghi thanh ghi UART, GPIO, TIMER, SYSCTRL, SHA-256 cluster | Một truy cập một lần | 1 word | Cấu hình ngoại vi sai | REQ-FUNC-001…003 | D77, D95 |
| FEAT-003 | Ghi vào thanh ghi chỉ đọc, địa chỉ ngoài dải của ngoại vi | Báo lỗi về CPU | `SLVERR` | CPU không biết ghi thất bại | REQ-FUNC-004 | D95 |
| FEAT-004 | Burst nhầm tới vùng thanh ghi (ví dụ DMA đọc nhầm đích) | Từ chối thay vì treo | `SLVERR` | Bus treo hoặc ghi sai | REQ-FUNC-005 | D93, D95 |
| FEAT-005 | CPU và DMA cùng truy cập thanh ghi | Không bên nào bị đói | Luân phiên | Một hướng bị đói | REQ-FUNC-006 | D95 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0024 Issue E, AMBA APB Protocol (APB4); `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | Chuyển trạng thái IDLE → SETUP → ACCESS; `PSTRB`; `PPROT`; `PSLVERR` | Cầu là Requester APB; điều khoản cụ thể chưa đối chiếu từng mục (TBD-003) |
| REF-002 | ARM IHI 0022 (AMBA AXI) | Quy tắc bắt tay AXI; mã `RESP` | Như `axi_xbar` |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (REF-001, REF-002) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D77, D93, D95) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/axi_apb_bridge/axi_apb_bridge.yml` (D24).
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB4 | IHI 0024 Issue E | Requester | `PSTRB`, `PPROT`, `PSLVERR` dùng | Không dùng `PWAKEUP`, `PAUSER`… (APB5) |
| AMBA AXI4 | Subset | Slave | Giao dịch đơn | Không hỗ trợ burst (trả `SLVERR`), không exclusive, không outstanding nhiều giao dịch |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Ghi AXI đơn **PHẢI** tạo đúng một truy cập APB ghi với `paddr = awaddr`, `pwdata = wdata`, `pstrb = wstrb`, `pprot = awprot`, và dữ liệu **PHẢI** đến ngoại vi. | D95 | Mọi cấu hình | Mô phỏng: TEST-BR1, BR2; mutant B5, B6, B11 |
| REQ-FUNC-002 | Giao thức APB **PHẢI** theo IHI 0024: mỗi truy cập có một cycle setup (`psel = 1`, `penable = 0`) rồi access (`penable = 1`) giữ tới `pready`; `paddr`, `pwrite`, `pwdata`, `pstrb`, `pprot` **PHẢI** ổn định từ setup tới hết access; `psel = 0` khi rảnh. | REF-001 | Mọi cấu hình | Mô phỏng: kiểm giao thức trong mô hình APB (TEST-BR1…BR7); mutant B4, B14 |
| REQ-FUNC-003 | Đọc AXI đơn **PHẢI** tạo đúng một truy cập APB đọc với `pstrb = 0`, `pprot = arprot`, và trả một beat R có `rdata = prdata`, `rlast = 1`, ID bằng `arid`. | D95 | Mọi cấu hình | Mô phỏng: TEST-BR1, BR2; mutant B3, B13 |
| REQ-FUNC-004 | Khi `pslverr = 1` ở beat access cuối, B hoặc R **PHẢI** có mã `SLVERR` (`2'b10`) và dữ liệu đọc **PHẢI** bằng 0 nếu ngoại vi trả 0; khi `pslverr = 0` mã **PHẢI** là `OKAY`. | REF-001 | Mọi cấu hình | Mô phỏng: TEST-BR3; mutant B1, B2, B15 |
| REQ-FUNC-005 | Giao dịch có `len ≠ 0` **PHẢI** không tạo truy cập APB nào. Ghi: **PHẢI** nhận hết beat W (tới `wlast`) rồi trả B `SLVERR`. Đọc: **PHẢI** trả đúng `len + 1` beat R dữ liệu 0, mã `SLVERR`, `rlast` ở beat cuối. Giao dịch đơn kế tiếp **PHẢI** chạy bình thường. | D93, D95 | Mọi cấu hình | Mô phỏng: TEST-BR4; mutant B7, B8, B9, B10 |
| REQ-FUNC-006 | Khi AW và AR cùng chờ, cầu **PHẢI** luân phiên phục vụ để không hướng nào bị đói. | D95 | Mọi cấu hình | Mô phỏng: TEST-BR6; mutant B12 |
| REQ-IF-001 | Giao thức AXI: valid giữ tới ready, payload ổn định; `awready`/`wready`/`arready` chỉ lên khi cầu sẵn sàng nhận; B/R chỉ lên sau khi truy cập APB hoàn tất (hoặc ngay sau khi nuốt xong burst). | REF-002 | Mọi cấu hình | Mô phỏng: TEST-BR5, BR7 (wait state, backpressure) |
| REQ-RST-001 | Sau `rst_ni` về 0, cầu **PHẢI** về rảnh: `psel = 0`, `bvalid = 0`, `rvalid = 0`, và nhận giao dịch mới ngay sau khi nhả reset; giao dịch đang dở bị bỏ. | D22 | Mọi cấu hình | Mô phỏng: TEST-BR8 |
| REQ-PPA-001 | Trên FPGA cầu **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-ID4 | FEAT-001…006 | – | ID 4 bit | Cấu hình SoC (crossbar `IdWidth = 4` cộng bit master) | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-ID1 | FEAT-001…006 | – | ID 1 bit | Biên dưới | Mô phỏng, mutation |
| CFG-ID8 | FEAT-001…006 | – | ID 8 bit | Biên trên | Mô phỏng |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Chọn giao dịch | Chọn AW hoặc AR (luân phiên) khi rảnh, chốt ID, địa chỉ, `len`, `prot` | `s_aw*`, `s_ar*` | CLK-SYS / RST-SYS | `id_q`, `addr_q`, `len_q`, `prot_q`, `last_was_write_q` |
| FSM | `StIdle`, `StWData`, `StSetup`, `StAccess`, `StBResp`, `StRResp` | AXI, APB | CLK-SYS / RST-SYS | `state_q`, `is_write_q`, `burst_q`, `err_q`, `beat_q`, `wdata_q`, `strb_q`, `rdata_q` |

## Block diagram

![axi_apb_bridge — vẽ cho đồ án từ rtl/axi_apb_bridge/axi_apb_bridge.sv (nguồn docs/ip/axi_apb_bridge/axi_apb_bridge_block.dgm.yml)](axi_apb_bridge_block.svg){width=95%}

## Giao dịch và luồng dữ liệu

1. **Ghi đơn:** `StIdle` nhận AW → `StWData` nhận một beat W → `StSetup` (1 cycle) → `StAccess` (≥ 1 cycle, tới `pready`) → `StBResp` (chờ `bready`) → `StIdle`.
2. **Đọc đơn:** `StIdle` nhận AR → `StSetup` → `StAccess` → `StRResp` (chờ `rready`) → `StIdle`.
3. **Burst ghi:** `StIdle` nhận AW (`len ≠ 0`) → `StWData` nuốt các beat W tới `wlast` → `StBResp` `SLVERR`.
4. **Burst đọc:** `StIdle` nhận AR (`len ≠ 0`) → `StRResp`: `len + 1` beat, dữ liệu 0, `SLVERR`.

Một truy cập đơn không có wait state đi qua 5 trạng thái (ghi: `StIdle`, `StWData`, `StSetup`, `StAccess`, `StBResp`) hoặc 4 trạng thái (đọc), mỗi trạng thái kéo dài ít nhất một cycle; số cycle thực tế chưa đo (TBD-006). Thông lượng của truy cập thanh ghi là đủ vì CPU và DMA truy cập thưa.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `penable = 1` chỉ ở `StAccess`, ngay sau `StSetup` | Kiểm giao thức trong mô hình APB; mutant B4 |
| INV-002 | `psel = 0` khi rảnh | TEST-BR8 |
| INV-003 | Burst không bao giờ tạo `psel = 1` | TEST-BR4 (đếm truy cập APB); mutant B9 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-AXI | AXI4 slave, địa chỉ và dữ liệu 32 bit | Slave | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-APB | APB4 requester (`apb_req_t`, `apb_rsp_t` của `apb_pkg`) | Requester | Ra/vào | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/axi_apb_bridge/axi_apb_bridge.sv`. Kênh AXI: AW (`s_awvalid_i`, `s_awready_o`, `s_awid_i`, `s_awaddr_i`, `s_awlen_i`, `s_awprot_i`), W (`s_wvalid_i`, `s_wready_o`, `s_wdata_i`, `s_wstrb_i`, `s_wlast_i`), B (`s_bvalid_o`, `s_bready_i`, `s_bid_o`, `s_bresp_o`), AR (như AW), R (`s_rvalid_o`, `s_rready_i`, `s_rid_o`, `s_rdata_o`, `s_rresp_o`, `s_rlast_o`). `awsize`, `awburst`, `awlock`, `awcache` không có cổng: cầu bỏ qua (giao dịch đơn).

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `s_aw*`, `s_w*`, `s_ar*` | vào/ra | AXI4, ID `IdWidth` | Kênh yêu cầu | CLK-SYS | Giao thức | `ready` = 0 trừ khi sẵn sàng | Cạnh lên | Mọi |
| `s_b*`, `s_r*` | ra/vào | AXI4, ID `IdWidth` | Kênh phản hồi | CLK-SYS | Giao thức | `valid` = 0 | Cạnh lên | Mọi |
| `apb_req_o` | ra | struct `apb_req_t` (`psel`, `penable`, `pwrite`, `paddr`, `pwdata`, `pstrb`, `pprot`) | Yêu cầu APB4 | CLK-SYS | Giao thức | Mọi trường 0 | Cạnh lên | Mọi |
| `apb_rsp_i` | vào | struct `apb_rsp_t` (`pready`, `prdata`, `pslverr`) | Phản hồi APB4 | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |

## Hành vi giao thức

- AXI: `awready`/`arready` chỉ lên ở `StIdle`; `wready` chỉ lên ở `StWData` (nên W đến trước AW được giữ lại ở phía master); `bvalid`/`rvalid` giữ tới `bready`/`rready`; payload B/R từ thanh ghi nên ổn định.
- APB: `pready` có thể bằng 1 ngay ở cycle access đầu (không wait state) hoặc chậm; cầu không đặt giới hạn thời gian chờ (ERR-002).
- `psel`, `penable`, `pwrite`, `paddr`, `pwdata`, `pstrb`, `pprot` đến từ thanh ghi (trạng thái FSM) nên ổn định.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Crossbar | Đích của cầu trên crossbar **NÊN** đặt trong cấu hình không cho burst hoặc firmware **PHẢI** không gửi burst tới đó; burst vẫn an toàn nhưng trả `SLVERR`. | Đã chốt; `BurstEn` theo từng slave: TBD-001 của `axi_xbar` |
| Ngoại vi APB | Ngoại vi **PHẢI** trả `pready` trong thời gian hữu hạn. Không có timeout. | Đã chốt; timeout: TBD-002 |
| Địa chỉ | Cầu chuyển nguyên địa chỉ AXI sang `paddr`; ngoại vi dùng các bit thấp của chính nó. | Đã chốt |
| Reset | Reset cùng reset của crossbar và các ngoại vi. | Đã chốt |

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
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Mọi thanh ghi | Đồng bộ với CLK-SYS ở mức hệ thống | `StIdle`, mọi chốt về 0 |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `IdWidth` | Độ rộng ID AXI | 4 | ≥ 1 | bit | – | Độ rộng `*_id_*` và `id_q` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `beat_q`, `len_q` | 8 | Không dấu, 0…255 | – | Không tràn: `beat_q` dừng ở `len_q` |
| `pstrb` | 4 | Một bit mỗi byte | Ghi: `wstrb`; đọc: 0 | – |
| `bresp`/`rresp` | 2 | `2'b00` OKAY, `2'b10` SLVERR | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

| Trạng thái | Ý nghĩa | Chuyển tiếp |
|---|---|---|
| `StIdle` | Rảnh | AW → `StWData`; AR đơn → `StSetup`; AR burst → `StRResp` |
| `StWData` | Chờ beat W | Đơn: W → `StSetup`; burst: tới `wlast` → `StBResp` |
| `StSetup` | APB setup | → `StAccess` |
| `StAccess` | APB access | `pready` → `StBResp` (ghi) hoặc `StRResp` (đọc) |
| `StBResp` | Trả B | `bready` → `StIdle` |
| `StRResp` | Trả R | `rready` ở beat cuối → `StIdle` |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Ghi đơn | AW `len = 0` + W | Một truy cập APB ghi | B `OKAY`/`SLVERR` | 5 trạng thái, mỗi trạng thái ≥ 1 cycle |
| OP-002 Đọc đơn | AR `len = 0` | Một truy cập APB đọc | R `OKAY`/`SLVERR` | 4 trạng thái, mỗi trạng thái ≥ 1 cycle |
| OP-003 Burst | `len ≠ 0` | Không truy cập APB | `SLVERR` | Ghi: 1 trạng thái nhận AW, `len + 1` beat W, 1 trạng thái B; đọc: `len + 1` beat R |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Ghi đơn không wait state | `s_aw*`, `s_w*`, `psel`, `penable`, `pready`, `s_b*` | TBD-004 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Một FSM, không đệm. Khi cả AW và AR cùng chờ ở `StIdle`, bên không phải bên vừa được phục vụ được nhận (`last_was_write_q`).

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài các thanh ghi chốt giao dịch.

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
| ERR-001 | `pslverr = 1` khi access kết thúc | `SLVERR` trên B/R | Không | Không cần | Không áp dụng |
| ERR-002 | Ngoại vi không trả `pready` | Cầu kẹt ở `StAccess`, bus treo | Không | Reset; timeout: TBD-002 | Không áp dụng |
| ERR-003 | `len ≠ 0` | `SLVERR`, không truy cập APB | Không | Không cần | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh` (cấu hình `axi_apb_bridge`).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | **220,12 MHz** — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit | 164 LE / 132 FF, 0 M9K | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=axi_apb_bridge` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `axi_apb_bridge` | Toàn bộ cầu | Top | CLK-SYS / RST-SYS | IF-AXI, IF-APB |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

`AxiMaster` của `cocotbext-axi` (D96) lái cầu qua wrapper `dv/axi_apb_bridge/axi_apb_bridge_tb.sv` (tách struct APB thành tín hiệu rời); phía APB là mô hình Python tự viết: bộ nhớ theo word, `pslverr` khi địa chỉ có bit 20, wait state ngẫu nhiên, kiểm giao thức (setup trước access, tín hiệu ổn định, `pstrb = 0` khi đọc).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-BR1 | REQ-FUNC-001, 003 | `test_br1_single_rw`: 40 ghi rồi đọc lại địa chỉ ngẫu nhiên | Đúng dữ liệu; không vi phạm giao thức | Ngẫu nhiên | id4, id1, id8 |
| TEST-BR2 | REQ-FUNC-001, 003 | `test_br2_byte_strobes`: ghi 1, 2, 3 byte ở các lệch; `prot` 0, 1, 5, 7 | `pstrb` và `pprot` đúng; chỉ các byte đó đổi | Có định hướng | như trên |
| TEST-BR3 | REQ-FUNC-004 | `test_br3_slave_error`: địa chỉ gây `pslverr` | `SLVERR`; bộ nhớ không đổi; giao dịch sau vẫn chạy | Có định hướng | như trên |
| TEST-BR4 | REQ-FUNC-005 | `test_br4_burst_rejected`: burst ghi và đọc 16, 64, 1024 byte (sau một đọc khác 0) | `SLVERR`, đủ beat, dữ liệu 0, không truy cập APB | Biên | như trên |
| TEST-BR5 | REQ-FUNC-002, REQ-IF-001 | `test_br5_wait_states`: `pready` chậm 0…6 cycle | Đúng dữ liệu; không vi phạm APB | Ngẫu nhiên | như trên |
| TEST-BR6 | REQ-FUNC-006 | `test_br6_concurrent_rw`: 16 ghi và 16 đọc đồng thời | Cả hai hướng phục vụ; không chiếm > 3 lượt liên tiếp | Ngẫu nhiên | như trên |
| TEST-BR7 | REQ-IF-001 | `test_br7_axi_backpressure`: pause 40% mọi kênh AXI | Đúng dữ liệu | Ngẫu nhiên | như trên |
| TEST-BR8 | REQ-RST-001 | `test_br8_reset_midflight`: reset giữa lúc đang truyền | `psel = 0`; dùng lại được | Có định hướng | như trên |

## Mô hình tham chiếu và vector chính thức

Mô hình APB là bộ nhớ Python trong testbench; `AxiMaster` của `cocotbext-axi` (viết độc lập với RTL). Không có vector chính thức cho cầu.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA/formal cho cầu (TBD-005); kiểm giao thức APB nằm trong mô hình DV; chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/axi_apb_bridge/axi_apb_bridge_mutants.yml`; chạy `make mutate IP=axi_apb_bridge` (cấu hình id4, id1).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| B1 | B không báo `pslverr` | B1: id4: 6/8 test FAIL |
| B2 | R không báo `pslverr` | B2: id4: 6/8 test FAIL |
| B3 | `pstrb` khác 0 khi đọc | B3: id4: 8/8 test FAIL |
| B4 | `penable` lên ở pha setup | B4: id4: 8/8 test FAIL |
| B5 | `pwdata` không được chốt | B5: id4: 8/8 test FAIL |
| B6 | `pstrb` luôn `1111` | B6: id4: 7/8 test FAIL |
| B7 | `rlast` burst lệch một beat | B7: id4: 5/8 test FAIL |
| B8 | Burst ghi kết thúc ở beat W đầu | B8: id4: 5/8 test FAIL |
| B9 | Burst ghi bị coi như giao dịch đơn | B9: id4: 5/8 test FAIL |
| B10 | Burst đọc trả dữ liệu cũ | B10: id4: 5/8 test FAIL |
| B11 | `pprot` của ghi không được chuyển | B11: id4: 7/8 test FAIL |
| B12 | Ghi luôn được ưu tiên | B12: id4: 3/8 test FAIL |
| B13 | ID của đọc không được lưu | B13: id4: 8/8 test FAIL |
| B14 | Không chờ `pready` | B14: id4: 4/8 test FAIL |
| B15 | `pslverr` bị bỏ qua | B15: id4: 6/8 test FAIL |

## Kết quả

Nguồn: `results/sim/axi_apb_bridge/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-15 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | bridge | Icarus 13.0 | id4, id1, id8 (8 test mỗi cấu hình) | 8 × 3 | 0 |
| full | bridge | Verilator 5.054 | id4, id1, id8 | 8 × 3 | 0 |
| mutation | bridge | Icarus 13.0 | id4, id1 | 15/15 mutant bị bắt | 0 lọt |

Lint (`make lint IP=axi_apb_bridge`): sạch ở cả 4 bước.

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

Đầu ra AXI và APB đều từ thanh ghi hoặc từ hàm đơn giản của trạng thái; `awready`/`arready` phụ thuộc tổ hợp vào `awvalid`/`arvalid` (luân phiên). Đường vào `pready` → `state_q` là đường thanh ghi một mức logic.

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
| Ranh giới bảo mật, mô hình đe dọa | Cầu không kiểm quyền; `pprot` chỉ được chuyển tiếp để ngoại vi quyết định | Không áp dụng |
| Độ tin cậy | Burst và lỗi ngoại vi trả `SLVERR` thay vì treo; không có timeout nếu ngoại vi không trả `pready` (ERR-002) | REQ-FUNC-004, 005 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | FSM (`StWData`, `StSetup`, `StAccess`) | TEST-BR1, BR2; B5, B6, B11 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-FUNC-002 | `apb_req_o` | Kiểm giao thức; TEST-BR1…BR7; B4, B14 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-FUNC-003 | FSM (`StRResp`) | TEST-BR1, BR2; B3, B13 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-FUNC-004 | `err_q`, `s_bresp_o`, `s_rresp_o` | TEST-BR3; B1, B2, B15 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-FUNC-005 | `burst_q`, `beat_q` | TEST-BR4; B7…B10 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-FUNC-006 | `grant_w`, `last_was_write_q` | TEST-BR6; B12 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-IF-001 | cổng AXI | TEST-BR5, BR7 | Mô phỏng | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-RST-001 | thanh ghi | TEST-BR8 | Mô phỏng | Mọi | PASS (`results/sim/axi_apb_bridge/summary.csv`) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | id4 | Đạt: 220,12 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Ngoại vi APB trả `pready` trong thời gian hữu hạn | Không treo | Đã chốt |
| D77 | Quyết định | Hai mạng bus AXI + APB | Lý do tồn tại của cầu | Đã chốt |
| D93 | Quyết định | Crossbar trả `SLVERR` cho burst khi `BurstEn = 0` | Cùng quy ước với cầu | Đã chốt |
| D95 | Quyết định | Cổng thanh ghi DMA ở S4, bên trong qua cầu AXI→APB | Phạm vi cầu | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-002 | Chưa quyết | Timeout khi ngoại vi không trả `pready` | Chống treo | Sau lần chạy board đầu |
| TBD-003 | Chưa quyết | Đối chiếu từng điều khoản IHI 0024 | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-004 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-005 | Chưa quyết | SVA/formal cho cầu | Kiểm chứng | Nếu cần |
| TBD-006 | Chưa quyết | Đo độ trễ thực tế (cycle) của truy cập đơn | Hiệu năng | Khi có số liệu mức SoC |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Requester (APB) | Bên khởi tạo truy cập APB (trước đây là master) |
| Wait state | Số cycle `pready = 0` trong pha access |
| Burst | Giao dịch AXI có `len ≠ 0` |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D77, D93, D95, D97 trong `notes/decisions.md`.
