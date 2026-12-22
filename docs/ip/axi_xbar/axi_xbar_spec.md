---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "axi_xbar"
subtitle: "Crossbar AXI4 NumMasters × NumSlaves cấu hình hóa bằng tham số"
doc_id: "BLK-AXIXBAR-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "axi_xbar"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/axi_xbar/axi_xbar.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho crossbar axi_xbar (D85, D93, D98)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `axi_xbar`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-XB*` test của bench `xbar` · `X*` mutant · `FP-*` tính chất formal · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`axi_xbar` nối `NumMasters` master AXI4 với `NumSlaves` slave AXI4 qua một ma trận chuyển mạch, giải mã địa chỉ theo bản đồ `SlaveBase`/`SlaveMask`, phân xử round-robin khi nhiều master cùng gửi tới một slave, và trả về lỗi chuẩn (`DECERR`, `SLVERR`) cho địa chỉ trống hoặc burst khi burst bị tắt. Đây là lõi của `axi_interconnect_wrapper` (D83) trong SoC.

Hành vi quan sát được:

- Giao dịch của master tới địa chỉ trong vùng slave `i` xuất hiện ở cổng `m_*[i]`, với ID mở rộng thêm chỉ số master; phản hồi B/R về đúng master với ID gốc.
- Địa chỉ ngoài mọi vùng: trả `DECERR`; có `BurstEn = 0` mà `len ≠ 0`: trả `SLVERR`; không giao dịch nào tới slave thật.
- Mỗi master tại một thời điểm chỉ có giao dịch outstanding tới **một** slave cho mỗi hướng, tối đa `MaxOutstanding` giao dịch (D93).
- Hai master cùng gửi tới một slave được phân xử round-robin, không đói.

**Bao gồm:** giải mã, phân xử AW/AR, định tuyến W/B/R, slave lỗi nội bộ, kiểm tham số lúc elaborate. **Không bao gồm:** chuyển đổi độ rộng dữ liệu, chuyển đổi clock, giao dịch exclusive (`AxLOCK` chuyển tiếp, bỏ qua), diễn giải `AxBURST/AxCACHE/AxPROT` (chuyển tiếp), kênh QOS/REGION/USER, ngắt, thanh ghi, ngoại lệ bảo mật (không có phân quyền theo master).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7); thuần logic và thanh ghi, không bộ nhớ khối; ASIC hoãn (D97) |
| Chế độ hoạt động và tải | Cấu hình SoC: 4 master, 6 slave, ID 4 bit, burst bật, 4 outstanding, 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | Không phân quyền theo master; kiểm soát truy cập là việc của khối ngoại vi |
| Phụ thuộc bên ngoài | `prim_arb_rr` (BLK-ARBRR-001) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Giải mã địa chỉ theo `SlaveBase`/`SlaveMask`, `DECERR` cho địa chỉ trống | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Định tuyến giao dịch đơn và burst, đường ghi và đường đọc | Bắt buộc | Luôn có | REQ-FUNC-002, 003 |
| FEAT-003 | Phân xử round-robin AW/AR tại mỗi slave | Bắt buộc | `NumMasters > 1` | REQ-FUNC-004 |
| FEAT-004 | W theo thứ tự AW; B/R theo bit ID cao | Bắt buộc | Luôn có | REQ-FUNC-005, 006 |
| FEAT-005 | Một slave mỗi hướng, giới hạn outstanding | Bắt buộc | Luôn có | REQ-FUNC-007, 008 |
| FEAT-006 | `BurstEn = 0`: từ chối burst bằng `SLVERR` | Tùy chọn | `BurstEn = 0` | REQ-FUNC-003 |
| FEAT-007 | Slave lỗi nội bộ nhận hết W, trả đủ beat R | Bắt buộc | Luôn có | REQ-FUNC-009 |
| FEAT-008 | Kiểm tham số và bản đồ địa chỉ lúc elaborate | Bắt buộc | Luôn có | REQ-CFG-001, 002 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Ibex truy cập nhầm địa chỉ (con trỏ hỏng) | Lỗi bus trả về thay vì treo | `DECERR` trong một vài cycle | CPU treo vì không ai trả lời | REQ-FUNC-001 | D93 |
| FEAT-002 | Ibex nạp lệnh và dữ liệu từ SRAM; DMA đọc 4 KB | Burst tới 256 beat | `len` 0…255 | Mất hiệu năng hoặc sai dữ liệu | REQ-FUNC-002, 003 | D84, D94 |
| FEAT-003 | Ibex và DMA cùng truy cập SRAM | Không master nào bị chặn mãi | Chờ ≤ N − 1 lần cấp | Một master đói → treo hệ thống | REQ-FUNC-004 | D93 |
| FEAT-004 | Nhiều master ghi cùng lúc | Dữ liệu W không lẫn giữa các master | Theo thứ tự AW | Ghi nhầm dữ liệu vào SRAM | REQ-FUNC-005 | D93 |
| FEAT-005 | Ibex và DMA chỉ dùng một ID | Đúng AXI cho mọi ID, ít logic | 4 outstanding | Phản hồi sai thứ tự | REQ-FUNC-007 | D93 |
| FEAT-006 | Đích chỉ hỗ trợ giao dịch đơn (cầu APB) | Từ chối burst thay vì làm hỏng | `SLVERR` | Cầu nhận burst không hỗ trợ | REQ-FUNC-003 | D93, D95 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0022 (AMBA AXI), bản trong `docs/references/specs/` | Quy tắc bắt tay `VALID`/`READY`; mã phản hồi `OKAY`, `SLVERR`, `DECERR` | Bản đồ mã `RESP` và quy tắc valid giữ tới ready áp dụng cho mọi cổng của crossbar (FP-001…FP-006). Điều khoản cụ thể chưa đối chiếu từng mục (TBD-004) |
| REF-002 | `cocotbext-axi` 0.1.28 (MIT), D96 | `AxiMaster`, `AxiRam` làm mô hình bus độc lập | Là công cụ DV, không phải chuẩn |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (REF-001) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D85, D90, D93, D98) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/axi_xbar/axi_xbar.yml` (D24).
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4 | Subset: INCR/FIXED/WRAP chuyển tiếp không diễn giải | Crossbar | Không có QOS/REGION/USER; không exclusive | Không hỗ trợ giao dịch exclusive; mỗi master chỉ outstanding tới một slave mỗi hướng (chặt hơn chuẩn); `READY` của AW/AR (demux) và B/R (mux) phụ thuộc `VALID` cùng kênh (chuẩn cho phép) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Giao dịch tới địa chỉ trong vùng slave `i` (`(addr & ~SlaveMask[i]) == SlaveBase[i]`) **PHẢI** đến cổng `m_*[i]` và không đến cổng nào khác; giao dịch tới địa chỉ ngoài mọi vùng **PHẢI** nhận `DECERR` (đủ `len + 1` beat R, dữ liệu 0, `rlast` ở beat cuối; ghi: nhận hết W rồi trả một B) và **PHẢI** không đến slave thật nào. | D93 | Mọi cấu hình | Mô phỏng: TEST-XB1, XB2, XB8; formal FP-007; mutant X4, X5, X6, X23 |
| REQ-FUNC-002 | Giao dịch đơn (`len = 0`) từ mọi master tới mọi slave, ghi rồi đọc lại, **PHẢI** hoàn tất `OKAY` và dữ liệu đọc **PHẢI** bằng dữ liệu đã ghi. | D93 | Mọi cấu hình | Mô phỏng: TEST-XB1, XB2, XB8 |
| REQ-FUNC-003 | Burst (`len` tới 255, dữ liệu 32 bit, kể cả địa chỉ đầu không thẳng hàng) **PHẢI** được chuyển nguyên vẹn khi `BurstEn = 1`. Khi `BurstEn = 0`, giao dịch có `len ≠ 0` **PHẢI** nhận `SLVERR` và **PHẢI** không đến slave thật; giao dịch đơn **PHẢI** vẫn `OKAY`. | D93 | Mọi cấu hình | Mô phỏng: TEST-XB3, XB7; formal FP-008; mutant X7, X8, X20 |
| REQ-FUNC-004 | Tại mỗi slave, khi nhiều master cùng yêu cầu liên tục, các kênh AW và AR **PHẢI** được cấp theo round-robin: mỗi master nhận đúng 1/N số lần, không master nào bị bỏ qua quá N − 1 lần liên tiếp. | D93 | `NumMasters > 1` | Mô phỏng: TEST-XB4; mutant X15, X16 |
| REQ-FUNC-005 | Kênh W tới một slave **PHẢI** theo đúng thứ tự AW đã được slave đó nhận: beat W của master `m` chỉ đến slave khi AW của `m` đứng đầu hàng đợi thứ tự; dữ liệu của hai master không được lẫn. | D93 | Mọi cấu hình | Mô phỏng: TEST-XB7, XB8; mutant X13, X14, X22 |
| REQ-FUNC-006 | Phản hồi B và R **PHẢI** về đúng master đã phát giao dịch, mang ID gốc của master đó (ID phía slave = `{chỉ số master, ID master}`, rộng `IdWidth + $clog2(NumMasters)`). | D93 | Mọi cấu hình | Mô phỏng: TEST-XB7, XB8; formal FP-005; mutant X11, X17, X18, X19 |
| REQ-FUNC-007 | Mỗi master tại một thời điểm **PHẢI** chỉ có giao dịch outstanding tới một slave cho mỗi hướng (ghi, đọc); đổi slave chỉ khi không còn giao dịch outstanding theo hướng đó. | D93 | Mọi cấu hình | Mô phỏng: monitor thứ tự ở mọi test, TEST-XB5; formal FP-009; mutant X1, X2, X10 |
| REQ-FUNC-008 | Số giao dịch outstanding của một master mỗi hướng **PHẢI** không vượt `MaxOutstanding`. | D93 | Mọi cấu hình | Mô phỏng: monitor, TEST-XB5; formal FP-010; mutant X3, X9, X12 |
| REQ-FUNC-009 | Slave lỗi nội bộ **PHẢI** nhận hết beat W (tới `wlast`) trước khi trả B, và **PHẢI** trả đúng `len + 1` beat R với `rlast` ở beat cuối. | D93 | Mọi cấu hình | Mô phỏng: TEST-XB1, XB3; mutant X20, X21 |
| REQ-IF-001 | Ở mọi cổng, `VALID` đã lên **PHẢI** giữ tới khi có `READY` và payload **PHẢI** ổn định trong thời gian đó (AW, W, AR phía slave; B, R phía master). | REF-001 | Mọi cấu hình | Formal FP-001…FP-004 (BMC) |
| REQ-IF-002 | Crossbar **PHẢI** không tạo vòng tổ hợp giữa `READY` và `VALID`; `READY` phụ thuộc payload **PHẢI** được gate bằng `VALID` cùng kênh để giá trị không xác định của payload chưa hợp lệ không lan ra `READY`. | D98 | Mọi cấu hình | Mô phỏng Icarus (4 trạng thái) mọi test; kiểm tra mã |
| REQ-CFG-001 | Khi `NumMasters` ngoài 1…8, `NumSlaves` ngoài 1…16, `IdWidth` ngoài 1…8 hoặc `MaxOutstanding` ngoài 1…16, elaboration **PHẢI** dừng với thông báo lỗi. | D93 | Mọi cấu hình | Mô phỏng: config `bad_m0`, `bad_s17`, `bad_id0`, `bad_id9`, `bad_mo0` (`_expect: elab_fail`) |
| REQ-CFG-002 | Khi `SlaveMask` không có dạng 2^k − 1, `SlaveBase` không thẳng hàng theo `SlaveMask`, hoặc hai vùng chồng nhau, elaboration **PHẢI** dừng với thông báo lỗi. | D93 | Mọi cấu hình | Mô phỏng: config `bad_mask`, `bad_align`, `bad_overlap` |
| REQ-RST-001 | Khi `rst_ni` về 0, mọi giao dịch đang treo **PHẢI** bị bỏ, mọi `VALID` đầu ra về 0 và crossbar **PHẢI** dùng lại được ngay sau khi nhả reset. | D22 | Mọi cấu hình | Mô phỏng: TEST-XB9 |
| REQ-PPA-001 | Trên FPGA, cấu hình `soc` **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA, `soc` | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-SOC | FEAT-001…005, 007, 008 | – | 4 master, 6 slave, ID 4, 4 outstanding, burst | Cấu hình FPGA của SoC | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-MIN | FEAT-001, 002, 005…008 | FEAT-003 (một master), burst | 1 master, 1 slave, ID 1, 1 outstanding | Suy biến | Mô phỏng, formal `min` |
| CFG-NOB | FEAT-001…008 | burst | 4 master, 6 slave, 1 outstanding, `BurstEn = 0` | Chỉ giao dịch đơn (đích cầu APB) | Mô phỏng, mutation (X7, X8, X20), tổng hợp |
| CFG-ODD | FEAT-001…008 | – | 3 master, 5 slave, ID 2, 2 outstanding | Kích thước không lũy thừa 2 | Mô phỏng, mutation |
| CFG-WIDE | FEAT-001…008 | – | 8 master, 16 slave, ID 8, 16 outstanding | Biên trên | Mô phỏng |
| CFG-BAD | – | – | Tham số hoặc bản đồ sai | Bị từ chối lúc elaborate | `_expect: elab_fail` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `axi_xbar_demux` (mỗi master một khối) | Giải mã AW/AR, áp quy tắc một slave mỗi hướng và giới hạn outstanding, đưa W theo slave hiện tại, chọn B/R từ slave hiện tại | Cổng `s_*` của master; bó chung và `valid` riêng từng slave | CLK-SYS / RST-SYS | `cnt_w_q`, `cnt_r_q`, `cur_w_q`, `cur_r_q`, `wpend_q` |
| `axi_xbar_err_slv` (trong mỗi demux) | Slave lỗi nội bộ: `DECERR` và `SLVERR` | AW/W/AR, B/R | CLK-SYS / RST-SYS | Hai hàng đợi `axi_xbar_idxq` (sâu `MaxOutstanding`), bộ đếm beat R |
| `axi_xbar_mux` (mỗi slave một khối) | Phân xử AW/AR (`prim_arb_rr`, khóa khi chờ ready), gắn chỉ số master vào ID, hàng đợi W, định tuyến B/R | Bó của mọi master; cổng `m_*` của slave | CLK-SYS / RST-SYS | `aw_hold_q`, `ar_hold_q`, hàng đợi W (sâu `NumMasters × MaxOutstanding`) |
| `axi_xbar_idxq` | FIFO thanh ghi nhỏ, đọc đầu hàng tổ hợp | push/pop | CLK-SYS / RST-SYS | `Depth × Width` bit (thanh ghi, không M9K) |
| `axi_xbar_pkg` | Hằng số và bố cục bó tín hiệu | – | – | – |
| `axi_xbar` | Kiểm tham số lúc elaborate; ghép các demux, mux; đóng gói bó từ/ra cổng | Toàn bộ cổng | CLK-SYS / RST-SYS | – |

## Block diagram

![axi_xbar — vẽ cho đồ án từ rtl/axi_xbar/axi_xbar.sv (nguồn docs/ip/axi_xbar/axi_xbar_block.dgm.yml)](axi_xbar_block.svg){width=45%}

![axi_xbar_demux — nguồn docs/ip/axi_xbar/axi_xbar_demux.dgm.yml](axi_xbar_demux.svg){width=100%}

![axi_xbar_mux — nguồn docs/ip/axi_xbar/axi_xbar_mux.dgm.yml](axi_xbar_mux.svg){width=83%}

## Giao dịch và luồng dữ liệu

1. **Ghi:** master đưa AW. Demux giải mã chọn slave `j` (hoặc slave lỗi), chỉ nhận khi (số outstanding < `MaxOutstanding`) và (số outstanding = 0 hoặc `j` bằng slave hiện tại). Mux của slave `j` phân xử AW giữa các master, gắn chỉ số master vào ID và đẩy chỉ số vào hàng đợi W khi AW bắt tay.
2. **W:** demux chỉ gửi W sau khi AW đã được nhận (`wpend_q > 0`), tới slave hiện tại. Mux lấy W của master ở đầu hàng đợi, lấy chỉ số ra khỏi hàng ở beat `wlast`.
3. **B:** slave trả B với ID mở rộng; mux đọc chỉ số master từ các bit ID cao, đưa B về master đó với ID gốc; demux của master giảm bộ đếm khi B bắt tay.
4. **Đọc:** như ghi nhưng không có W; R về master theo bit ID cao, bộ đếm giảm ở beat `rlast`.
5. **Lỗi:** AW/AR tới địa chỉ trống hoặc burst khi `BurstEn = 0` được gửi vào slave lỗi trong demux; slave lỗi nhận hết W rồi trả B, hoặc trả `len + 1` beat R, với mã `DECERR` (địa chỉ trống) hoặc `SLVERR` (burst bị tắt).

Quy tắc một slave mỗi hướng làm B/R về một master chỉ đến từ một slave, nên không cần bộ phân xử R/B (D98).

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Số outstanding của master theo mỗi hướng ≤ `MaxOutstanding` | Monitor DV; formal FP-010 |
| INV-002 | Một master có outstanding tới ≤ 1 slave mỗi hướng | Monitor DV; formal FP-009 |
| INV-003 | B/R chỉ về master có giao dịch outstanding | Formal FP-005 |
| INV-004 | AW/AR phía slave `j` chỉ mang địa chỉ thuộc vùng `j` | Formal FP-007 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-S | AXI4 (subset), mảng `NumMasters` cổng `s_*` | Slave của master | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-M | AXI4 (subset), mảng `NumSlaves` cổng `m_*` | Master của slave | Vào/ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/axi_xbar/axi_xbar.sv`. Mọi cổng `s_*`, `m_*` là mảng packed theo chỉ số master/slave (phần tử `i` ở `[i*W +: W]`). Kênh: AW (`awvalid/awready/awid/awaddr/awlen/awsize/awburst/awlock/awcache/awprot`), W (`wvalid/wready/wdata/wstrb/wlast`), B (`bvalid/bready/bid/bresp`), AR (như AW), R (`rvalid/rready/rid/rdata/rresp/rlast`).

| Cổng | Chiều | Độ rộng mỗi phần tử | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `s_*` | vào/ra | AXI4, ID `IdWidth`, địa chỉ 32, dữ liệu 32 | Cổng phía master; chiều theo kênh AXI (crossbar là slave) | CLK-SYS | Giao thức | `valid`/`ready` = 0 | Cạnh lên | `NumMasters` phần tử |
| `m_*` | vào/ra | AXI4, ID `IdWidth + $clog2(NumMasters)`, địa chỉ 32, dữ liệu 32 | Cổng phía slave; chiều theo kênh AXI (crossbar là master) | CLK-SYS | Giao thức | `valid` = 0 | Cạnh lên | `NumSlaves` phần tử |

## Hành vi giao thức

- Mọi kênh theo quy tắc bắt tay AXI: một lần truyền khi `valid` và `ready` cùng bằng 1; `valid` giữ tới `ready` (REQ-IF-001).
- `READY` của AW/AR (phía master) phụ thuộc địa chỉ; được gate bằng `VALID` (REQ-IF-002). `READY` của B/R phía slave phụ thuộc chỉ số master trong ID; gate bằng `VALID` của slave.
- Master **PHẢI** giữ `AWVALID`, `WVALID`, `ARVALID` ổn định theo chuẩn; crossbar không yêu cầu W đến cùng hoặc trước AW (W chưa có AW được giữ ở demux tới khi AW được nhận).
- `AxBURST/AxCACHE/AxPROT/AxLOCK/AxSIZE` được chuyển tiếp nguyên trạng, không diễn giải.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Bản đồ địa chỉ | Bên tích hợp **PHẢI** truyền `SlaveBase`/`SlaveMask` hợp lệ (REQ-CFG-002). Mặc định: vùng `i` = `i << 24`, 16 MB. | Đã chốt |
| ID phía master | Master **PHẢI** dùng ID < `2^IdWidth`. | Đã chốt |
| Đích không hỗ trợ burst | Slave chỉ hỗ trợ giao dịch đơn (cầu APB) **NÊN** được nối với crossbar riêng có `BurstEn = 0`, hoặc firmware không phát burst tới đó. `BurstEn` là tham số toàn crossbar, không theo từng slave. | Đã chốt; theo từng slave: TBD-003 |
| Slave | Slave **PHẢI** trả phản hồi đúng ID đã nhận và tuân thủ quy tắc bắt tay AXI. Không có timeout: slave không trả lời sẽ làm master tương ứng treo. | Đã chốt; timeout: TBD-002 |
| Reset | Reset crossbar **PHẢI** đi cùng reset của master và slave; các bên đang có giao dịch dở bị bỏ (REQ-RST-001). | Đã chốt |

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
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Mọi thanh ghi và hàng đợi | Đồng bộ với CLK-SYS ở mức hệ thống | Bộ đếm = 0, hàng đợi rỗng, con trỏ phân xử = `N − 1` |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `NumMasters` | Số master | 4 | 1…8 | master | – | Số phần tử `s_*`; số demux; độ rộng ID phía slave; độ sâu hàng đợi W |
| `NumSlaves` | Số slave | 6 | 1…16 | slave | – | Số phần tử `m_*`; số mux; độ rộng chỉ số slave trong demux |
| `IdWidth` | Độ rộng ID phía master | 4 | 1…8 | bit | – | Độ rộng ID; độ rộng bó |
| `BurstEn` | Cho phép burst | 1 | 0, 1 | – | – | 0: `len ≠ 0` trả `SLVERR` |
| `MaxOutstanding` | Outstanding tối đa mỗi master mỗi hướng | 4 | 1…16 | giao dịch | – | Độ rộng bộ đếm; độ sâu hàng đợi W và hàng đợi slave lỗi |
| `SlaveBase` | Địa chỉ đầu các vùng (vector phẳng `[NumSlaves*32-1:0]`) | `i << 24` | Thẳng hàng theo `SlaveMask`, không chồng nhau | địa chỉ | `NumSlaves` | Giải mã |
| `SlaveMask` | Kích thước vùng − 1 (vector phẳng) | `32'h00FF_FFFF` mỗi vùng | Dạng 2^k − 1 | địa chỉ | `NumSlaves` | Giải mã |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `cnt_w_q`, `cnt_r_q`, `wpend_q` | `$clog2(MaxOutstanding + 1)` | Không dấu, 0…`MaxOutstanding` | – | Không tràn: chặn bằng điều kiện nhận AW/AR |
| `cur_w_q`, `cur_r_q`, chỉ số chọn slave | `$clog2(NumSlaves + 1)` | Không dấu; `NumSlaves` = slave lỗi | – | – |
| ID phía slave | `IdWidth + $clog2(NumMasters)` | `{chỉ số master, ID master}` | Chỉ số master ở các bit cao | – |
| Bó AW/AR | `IdWidth + 53` | `{id, addr, len, size, burst, lock, cache, prot}` | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM chung. Mỗi demux có bộ đếm và slave hiện tại theo từng hướng; slave lỗi có `wdone_q` (đã nhận đủ W) và bộ đếm beat R.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Ghi | AW + W của master, địa chỉ trong vùng `j` | Chuyển qua demux, mux; gắn chỉ số master | B `OKAY` từ slave `j` | Tổ hợp qua crossbar (không thanh ghi trên đường AW/W/AR) |
| OP-002 Đọc | AR của master | Như trên | R `OKAY` từ slave `j` | Tổ hợp qua crossbar |
| OP-003 Địa chỉ trống | AW/AR ngoài mọi vùng | Vào slave lỗi | `DECERR` | Vài cycle |
| OP-004 Burst bị tắt | `len ≠ 0`, `BurstEn = 0` | Vào slave lỗi | `SLVERR` | Vài cycle |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Ghi đơn: AW, W, B | `s_aw*`, `m_aw*`, `m_b*`, `s_b*` | TBD-005 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Phân xử ở mỗi slave giữa các master bằng `prim_arb_rr` (round-robin, con trỏ tiến khi có cấp). Khi `ready` chưa có, quyền cấp bị khóa cho bên đang được cấp (`aw_hold_q`, `ar_hold_q`) để valid và payload phía slave ổn định (REQ-IF-001). Đường AW/AR/W là tổ hợp (không thêm thanh ghi), nên độ trễ thêm bằng 0 cycle; thông lượng một master tới một slave là 1 beat/cycle trên W/R.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | Hàng đợi chỉ số master (W) | `NumMasters × MaxOutstanding` × `$clog2(NumMasters)` | Ghi: AW bắt tay; đọc: đầu hàng | 0 cycle (tổ hợp) | Không | Xóa về 0 | Không | Thanh ghi (không M9K) |
| MEM-002 | Hàng đợi slave lỗi (ghi, đọc) | `MaxOutstanding` × (`IdWidth + 2`), × (`IdWidth + 10`) | AW/AR | 0 cycle | Không | Xóa về 0 | Không | Thanh ghi |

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
| ERR-001 | Địa chỉ ngoài mọi vùng | `DECERR` trên B hoặc mọi beat R; ghi bị bỏ | Không | Không cần | Không áp dụng |
| ERR-002 | `BurstEn = 0` và `len ≠ 0` | `SLVERR` trên B hoặc mọi beat R; ghi bị bỏ | Không | Không cần | Không áp dụng |
| ERR-003 | Tham số hoặc bản đồ sai (REQ-CFG-001, 002) | Elaboration dừng với thông báo lỗi | Không | Sửa tham số | Không áp dụng |
| ERR-004 | Slave không trả lời | Master tương ứng treo (không có timeout) | Không | Reset; timeout: TBD-002 | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C, cấu hình `soc` | Quartus STA | `soc`: **72,41 MHz**; `nob`: 80,57 MHz — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ so với cụm SHA-256 | FPGA, `soc`, `nob` | Quartus fit | `soc` (4 × 6, ID 4, 4 outstanding, burst): 9 767 LE / 746 FF; `nob` (4 × 6, 1 outstanding, `BurstEn = 0`): 9 230 LE / 286 FF; 0 M9K (so: cluster n4 = 26 893 LE) | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=axi_xbar` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng. Tham số `SlaveBase`/`SlaveMask` là vector phẳng vì Icarus không hỗ trợ tham số mảng packed (D98).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `axi_xbar` | Top, kiểm tham số, ghép | Top | CLK-SYS / RST-SYS | IF-S, IF-M |
| `axi_xbar_demux` | Phía master | `g_demux[m].u_demux` | CLK-SYS / RST-SYS | Bó AW/W/B/AR/R |
| `axi_xbar_mux` | Phía slave | `g_mux[j].u_mux` | CLK-SYS / RST-SYS | Bó AW/W/B/AR/R |
| `axi_xbar_err_slv` | Slave lỗi | `u_err` trong demux | CLK-SYS / RST-SYS | AW/W/B/AR/R |
| `axi_xbar_idxq` | Hàng đợi nhỏ | trong mux và err_slv | CLK-SYS / RST-SYS | push/pop |
| `prim_arb_rr` | Phân xử round-robin | `u_arb_aw`, `u_arb_ar` trong mux | CLK-SYS / RST-SYS | req/gnt |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối. Các vòng `for` có cận cố định theo tham số.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Ba lớp: (1) mô phỏng cocotb với `cocotbext-axi` (`AxiMaster`, `AxiRam`, D96) qua wrapper cổng rời `dv/axi_xbar/axi_xbar_tb.sv` (sinh bởi `util/dvgen/axi_tb_wrap.py`), có monitor thứ tự D93 ở mọi test; (2) mutation (`dv/axi_xbar/axi_xbar_mutants.yml`); (3) formal BMC bằng SBY + bitwuzla (`dv/axi_xbar/formal/`). Kiểm tham số sai dùng `_expect: elab_fail` của `simflow`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-XB1 | REQ-FUNC-001, 002 | `test_xb1_decode_decerr`: biên đầu/cuối mọi vùng từ mọi master; địa chỉ trống (kể cả ngay sau vùng cuối) | Đúng slave; `DECERR` và dữ liệu 0 cho địa chỉ trống | Có định hướng | soc, min, nob, odd, wide |
| TEST-XB2 | REQ-FUNC-002 | `test_xb2_single_all_pairs`: giao dịch đơn mọi cặp master × slave | Đọc lại đúng; các slave khác không đổi | Có định hướng | như trên |
| TEST-XB3 | REQ-FUNC-003 | `test_xb3_burst`: 4, 64, 1024, 33 byte không thẳng hàng | OKAY và đúng dữ liệu; `BurstEn = 0`: `SLVERR`, không ghi | Biên | như trên |
| TEST-XB4 | REQ-FUNC-004 | `test_xb4_round_robin_fair`: mọi master cùng ghi, rồi cùng đọc, từ slave 0 | Mỗi master đủ số lần; mọi cửa sổ N lần cấp không ai quá 2 | Công bằng | `NumMasters > 1` |
| TEST-XB5 | REQ-FUNC-007, 008 | `test_xb5_outstanding_order`: B/R của RAM bị giữ chậm; dồn `MaxOutstanding + 2` giao dịch vào một slave, rồi ngẫu nhiên | Không treo; dữ liệu đúng; monitor không báo vi phạm | Ngẫu nhiên có hướng | như trên |
| TEST-XB6 | REQ-FUNC-005, 006, REQ-IF-002 | `test_xb6_backpressure`: pause 30% trên mọi kênh, lưu lượng ngẫu nhiên | Khớp scoreboard | Ngẫu nhiên | như trên |
| TEST-XB7 | REQ-FUNC-005, 006 | `test_xb7_concurrent_writes`: mọi master ghi 64 byte đồng thời vào cùng slave và slave riêng | Dữ liệu không lẫn | Có định hướng | như trên |
| TEST-XB8 | REQ-FUNC-001…006 | `test_xb8_random_scoreboard`: 40 giao dịch ngẫu nhiên mỗi master, ~10% địa chỉ trống | Khớp scoreboard và RAM | Ngẫu nhiên (seed 11) | như trên |
| TEST-XB9 | REQ-RST-001 | `test_xb9_reset_midflight`: reset giữa lúc đang truyền | Dùng lại được ngay | Có định hướng | như trên |
| CFG-BAD | REQ-CFG-001, 002 | `bad_m0`, `bad_s17`, `bad_id0`, `bad_id9`, `bad_mo0`, `bad_overlap`, `bad_align`, `bad_mask` | Bị từ chối đúng thông báo | `_expect: elab_fail` | – |

## Mô hình tham chiếu và vector chính thức

Mô hình là scoreboard bộ nhớ Python trong testbench và `AxiRam` của `cocotbext-axi` (viết độc lập với RTL). Không có vector chính thức cho crossbar.

## Assertion và coverage

Formal BMC (`dv/axi_xbar/formal/axi_xbar_formal.v`, SBY, engine `smtbmc bitwuzla`): môi trường (master, slave) bị ràng buộc bằng `assume` theo AXI (valid giữ, payload ổn định, slave chỉ trả B sau khi nhận đủ W theo thứ tự AW, chỉ trả B/R cho giao dịch outstanding); DUT bị kiểm bằng `assert`.

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| FP-001 | assert | AW phía slave: valid giữ tới ready, ID/địa chỉ/len ổn định | REQ-IF-001 |
| FP-002 | assert | AR phía slave: như trên | REQ-IF-001 |
| FP-003 | assert | W phía slave: valid giữ, dữ liệu/`wlast` ổn định | REQ-IF-001 |
| FP-004 | assert | B và R phía master: valid giữ, payload ổn định | REQ-IF-001 |
| FP-005 | assert | B/R chỉ về master có giao dịch outstanding; AW/AR phía slave đến từ đúng master, ID và nội dung đúng | REQ-FUNC-006 |
| FP-006 | assert | `BurstEn = 0`: slave thật không bao giờ nhận `len ≠ 0` | REQ-FUNC-003 |
| FP-007 | assert | AW/AR tới slave `j` có địa chỉ trong vùng `j` | REQ-FUNC-001 |
| FP-008 | assert | (như FP-006, mức cấu hình `min`) | REQ-FUNC-003 |
| FP-009 | assert | Một slave mỗi hướng: giao dịch mới của master tới slave khác chỉ khi không còn outstanding | REQ-FUNC-007 |
| FP-010 | assert | Outstanding ≤ `MaxOutstanding` | REQ-FUNC-008 |
| FC-001…003 | cover | B tới master 0; R cuối tới master 0; AW tới slave cuối | Loại trừ chứng minh rỗng |

Phạm vi formal: BMC bị chặn độ sâu, **không phải chứng minh đầy đủ** (không có induction); chỉ chạy ở `min` (độ sâu 22) và `m2s2` (2 master × 2 slave, ID 1, 2 outstanding, độ sâu 14). Kết quả ở mục Kết quả.

## Mutation test

Nguồn: `dv/axi_xbar/axi_xbar_mutants.yml`; chạy `make mutate IP=axi_xbar` (cấu hình `soc`, `odd`; `nob` cho X7, X8, X20).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| X1 | Bỏ quy tắc một slave mỗi hướng (ghi) | X1: soc: 5/9 test FAIL |
| X2 | Như trên (đọc) | X2: soc: 5/9 test FAIL |
| X3 | Giới hạn outstanding ghi lệch một | X3: soc: 5/9 test FAIL |
| X4 | Giải mã lệch một bit | X4: soc: 9/9 test FAIL |
| X5 | AW luôn chọn slave 0 | X5: soc: 9/9 test FAIL |
| X6 | Địa chỉ trống trả `SLVERR` thay vì `DECERR` | X6: soc: 9/9 test FAIL |
| X7, X8 | `BurstEn = 0` vẫn cho burst ghi / đọc | X7: nob: 7/9 test FAIL; X8: nob: 7/9 test FAIL |
| X9 | `wpend_q` giảm mỗi beat thay vì mỗi burst | X9: soc: 7/9 test FAIL |
| X10 | Slave hiện tại của đường ghi luôn là 0 | X10: soc: 9/9 test FAIL |
| X11 | B luôn lấy từ slave 0 | X11: soc: 9/9 test FAIL |
| X12 | Đếm B theo valid thay vì bắt tay | X12: soc: 4/9 test FAIL |
| X13 | W luôn lấy từ master 0 | X13: soc: 9/9 test FAIL |
| X14 | Hàng đợi W lấy ra mỗi beat | X14: soc: 7/9 test FAIL |
| X15, X16 | Bộ phân xử AW / AR không nhận ack | X15: soc: 6/9 test FAIL; X16: soc: 6/9 test FAIL |
| X17, X18 | B / R luôn về master 0 | X17: soc: 9/9 test FAIL; X18: soc: 9/9 test FAIL |
| X19 | Không gắn chỉ số master vào ID | X19: soc: 9/9 test FAIL |
| X20 | Slave lỗi trả B không chờ `wlast` | X20: nob: 7/9 test FAIL |
| X21 | Slave lỗi đặt `rlast` sai | X21: soc: 9/9 test FAIL |
| X22 | Con trỏ ghi của hàng đợi tăng 2 | X22: soc: 9/9 test FAIL |
| X23 | Mã `DECERR` đổi thành `SLVERR` | X23: soc: 9/9 test FAIL |

Lỗi chỉ formal mới bắt được: bỏ khóa quyền `lock_i` của bộ phân xử AW (mux đổi master được cấp khi chưa ready, payload phía slave đổi trong lúc valid chờ). Mô phỏng không thấy vì RAM chỉ lấy mẫu tại bắt tay. Lỗi này **đã xảy ra thật** trong bản thảo RTL và được formal phát hiện (FP-002 `A_AR_HOLD`), sau đó mới sửa.

## Kết quả

Nguồn: `results/sim/axi_xbar/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-15 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`, `dv/axi_xbar/formal/` (kết quả SBY chạy lại bằng `bash dv/axi_xbar/formal/run_formal.sh`).

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | xbar | Icarus 13.0 | `soc`, `min`, `nob`, `odd`, `wide` (9 test mỗi cấu hình) | 9 × 5 | 0 |
| full | xbar | Icarus 13.0 | 8 cấu hình `bad_*` (`_expect: elab_fail`) | 8 | 0 |
| full | xbar | Verilator 5.054 | như trên | 9 × 5 + 8 | 0 |
| mutation | xbar | Icarus 13.0 | `soc`, `odd` (`nob` cho X7, X8, X20) | 23/23 mutant bị bắt | 0 lọt |

Formal (SBY v0.70, `smtbmc bitwuzla`): `bmc_min` (độ sâu 22) **PASS**; `bmc_m2s2` (độ sâu 14) **PASS**; `cover_min`, `cover_m2s2` **PASS** (cả ba sự kiện cover đạt được). Mutant chỉ-formal (bỏ `lock_i` của bộ phân xử AW): `bmc_m2s2` **FAIL** sau 2 bước (đúng như mong đợi). BMC bị chặn độ sâu, không phải chứng minh đầy đủ (TBD-004).

Lint (`make lint IP=axi_xbar`): sạch ở cả 4 bước. Phát hiện trong quá trình kiểm chứng: (1) formal tìm ra lỗi thật chưa thể thấy bằng mô phỏng (bộ phân xử đổi master khi slave chưa ready), đã sửa; (2) mô phỏng Icarus (4 trạng thái) lộ X của payload làm `ready` thành X, đã gate bằng `valid` (REQ-IF-002); (3) wrapper DV phải kẹp độ rộng tham số, nếu không config sai làm `ivl` cấp bộ nhớ vô hạn (D98).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97) |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27); phép đo dùng 20 ns | `derive_clock_uncertainty` | Một nhóm | `fpga/de0-nano/synth_ip/<tên>.sdc` (sinh tự động) |

## Ngân sách timing giao tiếp

Đường AW/AR/W từ cổng `s_*` qua giải mã, phân xử đến cổng `m_*` là tổ hợp; đường `ready` quay lại master cũng tổ hợp (qua phân xử và `ready` của slave). Đây là đường găng; bên tích hợp **NÊN** nối đầu ra `ready` của slave trực tiếp từ thanh ghi và **PHẢI** tính đường này vào ngân sách timing của toàn SoC. Độ sâu logic tăng theo `NumMasters` và `NumSlaves`.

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
| Ranh giới bảo mật, mô hình đe dọa | Crossbar không kiểm quyền truy cập theo master; mọi master truy cập mọi vùng. Kiểm soát (ví dụ chặn firmware ghi vào SYSCTRL, khóa JTAG) là việc của khối ngoại vi và của cầu JTAG (REQ-DBG) | Không áp dụng |
| Độ tin cậy | Địa chỉ trống trả lỗi thay vì treo; round-robin chống đói. Không có timeout nếu slave không trả lời (ERR-004) | REQ-FUNC-001, 004 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `axi_xbar_demux` (giải mã), `axi_xbar_err_slv` | TEST-XB1, XB2, XB8; FP-007; X4, X5, X6, X23 | Mô phỏng, formal, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-002 | demux, mux | TEST-XB1, XB2, XB8 | Mô phỏng | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-003 | demux (nhánh `BurstEn`) | TEST-XB3, XB7; FP-006; X7, X8, X20 | Mô phỏng, formal, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-004 | mux (`u_arb_aw`, `u_arb_ar`) | TEST-XB4; X15, X16 | Mô phỏng, mutation | `NumMasters > 1` | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-005 | mux (hàng đợi W) | TEST-XB7, XB8; X13, X14, X22 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-006 | mux (gắn/tách ID) | TEST-XB7, XB8; FP-005; X11, X17, X18, X19 | Mô phỏng, formal, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-007 | demux (`aw_ok`, `ar_ok`) | Monitor, TEST-XB5; FP-009; X1, X2, X10 | Mô phỏng, formal, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-008 | demux (bộ đếm) | Monitor, TEST-XB5; FP-010; X3, X9, X12 | Mô phỏng, formal, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-FUNC-009 | `axi_xbar_err_slv` | TEST-XB1, XB3; X20, X21 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-IF-001 | mux (`*_hold_q`), demux | FP-001…004 | Formal BMC | `min`, `m2s2` | PASS (formal BMC `min` độ sâu 22, `m2s2` độ sâu 14) |
| REQ-IF-002 | demux, mux (gate `ready`) | Mọi test Icarus; kiểm tra mã | Mô phỏng 4 trạng thái | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-CFG-001 | `axi_xbar` (`g_bad_*`) | `bad_m0`, `bad_s17`, `bad_id0`, `bad_id9`, `bad_mo0` | Elaboration | – | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-CFG-002 | `axi_xbar` (`g_chk_region`) | `bad_overlap`, `bad_align`, `bad_mask` | Elaboration | – | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-RST-001 | mọi thanh ghi | TEST-XB9 | Mô phỏng | Mọi | PASS (`results/sim/axi_xbar/summary.csv`) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | `soc` | Đạt: 72,41 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Mọi cổng cùng một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Master và slave tuân thủ quy tắc bắt tay AXI | FP-001…004 chỉ đúng với môi trường tuân thủ | Đã chốt |
| ASM-003 | Giả định | Địa chỉ và dữ liệu 32 bit; một clock | Không có chuyển đổi độ rộng | Đã chốt |
| D85 | Quyết định | Crossbar tự viết, cấu hình hóa | Lý do tồn tại của IP | Đã chốt |
| D90 | Quyết định | Tham số hóa số master/slave/ID/burst/outstanding | Danh sách tham số | Đã chốt |
| D93 | Quyết định | Round-robin, một slave mỗi hướng, `DECERR`/`SLVERR` | Hành vi chính | Đã chốt |
| D96 | Quyết định | BFM `cocotbext-axi` | Công cụ DV | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| D98 | Quyết định | Điều chỉnh cài đặt so với D93 (không có bộ phân xử R/B, hàng đợi tự viết, vector phẳng) | Kiến trúc đã mô tả ở trên | Đã chốt |
| TBD-001 | Chưa quyết | Cấu hình `BurstEn` theo từng slave | Đích chỉ hỗ trợ giao dịch đơn | Khi ghép SoC (D95) |
| TBD-002 | Chưa quyết | Timeout khi slave không trả lời | Chống treo | Sau lần chạy board đầu |
| TBD-003 | Chưa quyết | Đối chiếu từng điều khoản IHI 0022 cho REQ-IF-001 | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-004 | Chưa quyết | Chứng minh đầy đủ (induction) thay vì BMC | Độ tin cậy formal | Nếu cần |
| TBD-005 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-006 | Chưa quyết | Cấu hình `wide` trong formal | Phạm vi formal | Nếu cần |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Outstanding | Giao dịch đã nhận AW/AR nhưng chưa nhận B / beat R cuối |
| Bó (bundle) | Các trường của một kênh AXI ghép thành một vectơ nội bộ |
| Slave lỗi | Slave nội bộ trả `DECERR`/`SLVERR` |
| BMC | Bounded model checking: kiểm đến một độ sâu cố định, không phải chứng minh đầy đủ |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D85, D90, D93, D96, D97, D98 trong `notes/decisions.md`.
