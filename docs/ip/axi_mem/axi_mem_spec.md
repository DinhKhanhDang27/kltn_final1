---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "axi_mem"
subtitle: "Bộ nhớ trên chip làm slave AXI4 32 bit (BootROM và SRAM)"
doc_id: "BLK-AXIMEM-001"
version: "0.1"
date: "2026-12-19"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "axi_mem"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/axi_mem/axi_mem.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-19"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho khối nhớ axi_mem (BootROM S0, SRAM S1 của SoC)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `axi_mem`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-MEM*`, `TEST-ROM*`, `TEST-INI*` test của các bench `ram`, `rom`, `init` · `M*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`axi_mem` là bộ nhớ trên chip của SoC, nối vào `axi_xbar` như một slave AXI4 32 bit. Một IP phục vụ hai vai trò theo tham số: **BootROM** ở `0x0000_0000` (S0, `ReadOnly = 1`, nạp từ file hex) và **SRAM** ở `0x1000_0000` (S1, `ReadOnly = 0`, 64 KB trên FPGA). Mảng nhớ viết theo kiểu đồng bộ có byte enable (bốn mảng 8 bit, mỗi mảng một byte) để Quartus suy ra khối M9K của Cyclone IV E.

Hành vi quan sát được:

- Ghi: AW rồi W (W đến trước AW được giữ ở phía master vì `wready` chỉ lên sau AW); burst INCR 1…256 beat; `wstrb` chọn byte; một B cho cả burst. Thông lượng 1 beat/cycle.
- Đọc: AR rồi `len + 1` beat R; burst INCR 1…256 beat; thông lượng 1 beat/cycle; độ trễ AR → beat R đầu tiên cố định 2 cycle.
- Đọc và ghi độc lập: mỗi hướng có đường riêng, chạy song song, không chờ nhau.
- ID giữ nguyên: `bid` = `awid`, `rid` = `arid`; `rlast` đúng ở beat cuối.
- Lỗi: ghi vào ROM, `AxBURST` khác INCR, `AxSIZE` khác 2 trả `SLVERR` (đủ beat, bộ nhớ không đổi, dữ liệu đọc bằng 0); beat có địa chỉ ngoài vùng trả `DECERR`.
- Nội dung sau cấp nguồn: `InitFile` nếu khác rỗng, ngược lại không xác định (X trong mô phỏng; phần mềm phải ghi trước khi đọc). Nội dung **không** bị reset xóa.

**Bao gồm:** mảng nhớ, hai đường AXI, kiểm vùng và kiểm loại burst, khởi tạo từ file hex. **Không bao gồm:** giải mã địa chỉ giữa ROM và SRAM (`axi_xbar` làm, D83, D93); nhiều giao dịch outstanding mỗi hướng; thứ tự khác ngoài thứ tự nhận; WRAP và FIXED; giao dịch exclusive; ECC; macro SRAM của ASIC (OpenRAM, D28; chỉ khối FPGA được tổng hợp và đo ở phiên bản này); nạp lại nội dung lúc chạy (SRAM do phần mềm ghi qua AXI).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97); S0 BootROM, S1 SRAM |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7), M9K; ASIC hoãn (D97) |
| Chế độ hoạt động và tải | 50 MHz (D27); CPU nạp lệnh và dữ liệu, DMA đọc burst 16 word từ SRAM (D89, D94) |
| Bối cảnh bảo mật / đặc quyền | Không kiểm quyền: `AxPROT`, `AxCACHE`, `AxLOCK` bị bỏ qua; ROM là chỉ đọc theo tham số |
| Phụ thuộc bên ngoài | Không (một module, không package) |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Ghi INCR 1…256 beat, byte strobe | Bắt buộc | `ReadOnly = 0` | REQ-FUNC-001 |
| FEAT-002 | Đọc INCR 1…256 beat, `rlast`, thông lượng 1 beat/cycle | Bắt buộc | Luôn có | REQ-FUNC-002, REQ-PERF-001, 002 |
| FEAT-003 | Giữ ID cho B và R | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-004 | ROM: ghi trả `SLVERR` đủ AW/W/B | Bắt buộc | `ReadOnly = 1` | REQ-FUNC-004 |
| FEAT-005 | Từ chối FIXED, WRAP, size khác 4 byte bằng `SLVERR` | Bắt buộc | Luôn có | REQ-FUNC-005 |
| FEAT-006 | Địa chỉ ngoài vùng trả `DECERR` | Bắt buộc | Luôn có | REQ-FUNC-006 |
| FEAT-007 | Khởi tạo từ `InitFile` (rỗng: không khởi tạo) | Bắt buộc | Luôn có | REQ-FUNC-007 |
| FEAT-008 | Đọc và ghi độc lập, đồng thời | Bắt buộc | Luôn có | REQ-FUNC-008 |
| FEAT-009 | Mảng nhớ suy ra M9K | Bắt buộc | FPGA | REQ-PPA-002 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001, 002 | Ibex nạp lệnh, đọc/ghi biến; DMA đọc 16 word từ SRAM | Truy cập 1 word và burst | 1 word, 16 beat | Chương trình chạy sai, DMA mất beat | REQ-FUNC-001, 002 | D84, D89, D94 |
| FEAT-002 | DMA đẩy video vào cluster SHA-256 | 1 word/cycle | 16 beat, 50 MHz | Nghẽn đường B của cluster | REQ-PERF-001 | D89 |
| FEAT-003 | `axi_xbar` định tuyến B/R về master theo ID | ID rộng `IdWidth + $clog2(NumMasters)` | `IdWidth = 6` trong SoC | B/R về nhầm master | REQ-FUNC-003 | D85, D93 |
| FEAT-004 | BootROM không bị ghi đè khi firmware lỗi | Lỗi báo về CPU, không treo | `SLVERR` | ROM bị phá hoặc bus treo | REQ-FUNC-004 | D77 |
| FEAT-005, 006 | Lỗi cấu hình DMA hoặc con trỏ hỏng | Báo lỗi thay vì treo | `SLVERR`, `DECERR` | Ghi nhầm bộ nhớ, bus treo | REQ-FUNC-005, 006 | D93 |
| FEAT-007 | Bootloader nằm sẵn trong ROM lúc cấp nguồn | Nội dung có từ đầu | Ảnh `.hex` | Không khởi động được | REQ-FUNC-007 | D77 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0022 (AMBA AXI), bản trong `docs/references/specs/` | Quy tắc bắt tay `VALID`/`READY`; `AxBURST`, `AxSIZE`, `AxLEN`; mã `RESP` (`OKAY`, `SLVERR`, `DECERR`) | Quy định hành vi giao thức. Điều khoản cụ thể chưa đối chiếu từng mục (TBD-001) |
| REF-002 | `cocotbext-axi` 0.1.28 (MIT), D96 | `AxiMaster` làm nguồn kích thích độc lập | Công cụ DV, không phải chuẩn |
| REF-003 | Intel Quartus Prime Lite 24.1, hướng dẫn suy ra RAM (Recommended HDL Coding Styles) | Ghi có byte enable, đọc đồng bộ, thuộc tính `ramstyle`, khởi tạo bằng `$readmemh` | Chưa lưu bản gốc vào `docs/references/` (TBD-002); kết quả suy ra M9K dựa trên báo cáo Quartus thật (PPA-002) |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (REF-001) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D77, D84, D93, D94) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/axi_mem/axi_mem.yml` (D24).
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4 | Subset, dữ liệu 32 bit | Slave | INCR, size 4 byte, `AxLEN` 0…255, `WSTRB` | Từ chối FIXED, WRAP và size khác 4 byte (`SLVERR`); không exclusive; mỗi hướng một giao dịch tại một thời điểm; kết thúc burst ghi theo `AxLEN`, không theo `WLAST`; không kiểm biên 4 KB; bỏ qua `AxCACHE`, `AxPROT`, `AxLOCK`; không có `AxQOS`, `AxREGION`, `AxUSER` |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Burst ghi INCR `AxSIZE = 2`, 1…256 beat **PHẢI** ghi từng word tại địa chỉ tăng dần mỗi beat; chỉ byte có `wstrb = 1` được đổi; địa chỉ đầu không căn word được chấp nhận (các beat sau căn word); B **PHẢI** là `OKAY` khi mọi beat hợp lệ. | REF-001, D84 | `ReadOnly = 0` | Mô phỏng: TEST-MEM1, MEM2, MEM3, INI2; mutant M1, M2, M23 |
| REQ-FUNC-002 | Burst đọc INCR `AxSIZE = 2`, 1…256 beat **PHẢI** trả đúng `len + 1` beat R với dữ liệu tại địa chỉ tăng dần, `rlast = 1` chỉ ở beat cuối, `rresp = OKAY`. | REF-001 | Mọi cấu hình | Mô phỏng: TEST-MEM1, MEM4, ROM1; mutant M3, M4 |
| REQ-FUNC-003 | `bid` **PHẢI** bằng `awid` và `rid` **PHẢI** bằng `arid` của giao dịch tương ứng ở mọi beat, với mọi giá trị ID `IdWidth` bit. | REF-001, D93 | Mọi cấu hình | Bộ giám sát giao thức trong mọi test; TEST-MEM6; mutant M5, M6 |
| REQ-FUNC-004 | Khi `ReadOnly = 1`, mọi giao dịch ghi **PHẢI** nhận đủ AW và `len + 1` beat W rồi trả B `SLVERR`, và **PHẢI NOT** đổi nội dung bộ nhớ (mảng nhớ không có cổng ghi). | D77 | `ReadOnly = 1` | Mô phỏng: TEST-ROM2, ROM3, ROM4; mutant M7 |
| REQ-FUNC-005 | Giao dịch có `AxBURST` khác INCR hoặc `AxSIZE` khác 2 **PHẢI** nhận đủ beat, không đổi bộ nhớ và trả `SLVERR` (đọc: `len + 1` beat dữ liệu 0 mã `SLVERR`, `rlast` ở beat cuối; ghi: B `SLVERR`). Giao dịch hợp lệ kế tiếp **PHẢI** chạy bình thường. | D93 | Mọi cấu hình | Mô phỏng: TEST-MEM8, ROM4; mutant M12, M13, M22 |
| REQ-FUNC-006 | Beat có chỉ số word `addr[23:2] >= DepthWords` **PHẢI** không đổi bộ nhớ và có mã `DECERR` (đọc: dữ liệu 0). B của burst ghi mang mã lỗi đầu tiên gặp trong burst; các beat hợp lệ cùng burst vẫn được ghi hoặc đọc đúng. Khi `ReadOnly = 1`, ghi ngoài vùng trả `SLVERR` (lỗi ROM ưu tiên). | D93 | Mọi cấu hình | Mô phỏng: TEST-MEM7, ROM3; mutant M8…M11, M14, M15, M21 |
| REQ-FUNC-007 | Sau cấp nguồn mảng nhớ **PHẢI** chứa nội dung `InitFile` (một word 32 bit mỗi dòng, hex) nếu `InitFile` khác rỗng; nếu rỗng thì nội dung không xác định (không khởi tạo). Reset **PHẢI NOT** thay đổi nội dung mảng nhớ. | D77 | Mọi cấu hình | Mô phỏng: TEST-ROM1, INI1, INI3, MEM10; mutant M20 |
| REQ-FUNC-008 | Đọc và ghi **PHẢI** độc lập: một burst đọc và một burst ghi 256 beat cùng lúc **PHẢI** hoàn tất trong thời gian xấp xỉ một burst (không nối tiếp). Đọc và ghi cùng word cùng cycle cho dữ liệu đọc cũ hoặc mới (không xác định); đây là hợp lệ vì AXI không định thứ tự giữa kênh đọc và kênh ghi. | REF-001 | `ReadOnly = 0` | Mô phỏng: TEST-MEM5, MEM9; mutant M16, M19 |
| REQ-IF-001 | Ở mọi cổng ra: `bvalid`/`rvalid` đã lên **PHẢI** giữ tới khi `bready`/`rready`, và `bid`, `bresp`, `rid`, `rdata`, `rresp`, `rlast` **PHẢI** ổn định trong thời gian đó. Khi master chặn `rready`, dữ liệu **PHẢI** không mất. | REF-001 | Mọi cấu hình | Bộ giám sát giao thức; TEST-MEM9, MEM11, ROM4; mutant M17 |
| REQ-PERF-001 | Burst đọc **PHẢI** trả một beat mỗi cycle liên tiếp khi `rready = 1`; burst ghi **PHẢI** nhận một beat W mỗi cycle khi `wvalid = 1`. | D89 | Mọi cấu hình | Mô phỏng: TEST-MEM3 (burst ghi 256 beat ≤ 268 cycle), MEM4, ROM1 (R liên tiếp); mutant M18 |
| REQ-PERF-002 | Độ trễ từ cycle nhận AR tới beat R đầu tiên **PHẢI** là 2 cycle. | Thiết kế | Mọi cấu hình | Mô phỏng: TEST-MEM4, ROM1 |
| REQ-RST-001 | Sau `rst_ni` về 0, B và R **PHẢI** về nghỉ (`bvalid = 0`, `rvalid = 0`), `awready = arready = 1`, giao dịch đang dở bị bỏ; giao dịch mới chạy ngay sau khi nhả reset. | D22 | Mọi cấu hình | Mô phỏng: TEST-MEM10 |
| REQ-CFG-001 | Tham số `DepthWords` 1…2^22, `IdWidth` ≥ 1, `ReadOnly` 0/1, `InitFile` chuỗi. Vùng là `4 × DepthWords` byte tính từ địa chỉ 0 của slave; chỉ 24 bit thấp của địa chỉ được dùng, chọn vùng theo bit cao là việc của `axi_xbar`. | D93 | Mọi cấu hình | Mô phỏng ba cấu hình `ram`, `rom`, `init` (CFG-*) |
| REQ-PPA-001 | Trên FPGA khối **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |
| REQ-PPA-002 | Trên FPGA mảng nhớ **PHẢI** được suy ra thành khối M9K (không phải LE/FF) khi có cổng ghi. | D28 | FPGA, `ReadOnly = 0` | Báo cáo Quartus: PPA-002 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-RAM1024 (`w1024id6`) | FEAT-001…003, 005…009 | FEAT-004 | 1024 word (4 KB), ID 6 bit | ID rộng như SoC sau `axi_xbar`; một trang 4 KB trọn | Mô phỏng, mutation |
| CFG-RAM1000 (`w1000id1`) | như trên | FEAT-004 | 1000 word, ID 1 bit | Độ sâu không phải lũy thừa 2 (kiểm biên vùng giữa trang 4 KB), ID tối thiểu | Mô phỏng, mutation |
| CFG-RAM2048 (`w2048id4`) | như trên | FEAT-004 | 2048 word (8 KB), ID 4 bit | Vượt biên 4 KB (master tách burst) | Mô phỏng |
| CFG-ROM (`rom256`) | FEAT-002…007, 009 | FEAT-001 | 256 word, ID 6 bit, `InitFile` | BootROM | Mô phỏng, mutation |
| CFG-INI (`ini256`) | như CFG-RAM, có `InitFile` | FEAT-004 | 256 word, ID 4 bit | SRAM nạp sẵn | Mô phỏng |
| CFG-SRAM | như CFG-RAM | FEAT-004 | 16384 word (64 KB) | SRAM của SoC FPGA (`axi_mem_sram`) | Tổng hợp Quartus |
| CFG-ROMSYN | FEAT-002…007 | FEAT-001 | 2048 word (8 KB) | ROM FPGA, không `InitFile` (`axi_mem_rom`) | Tổng hợp Quartus |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Đường ghi | Nhận AW (chốt ID, địa chỉ, `len`, loại lỗi AW), nhận W mỗi beat, kiểm vùng, tích mã lỗi đầu tiên, trả B | `s_aw*`, `s_w*`, `s_b*` | CLK-SYS / RST-SYS | `wr_active_q`, `bvalid_q`, `bid_q`, `bresp_q`, `w_err_q`, `waddr_q`, `wcnt_q` |
| Đường đọc | Nhận AR (chốt ID, địa chỉ, `len`, loại lỗi AR), phát địa chỉ mỗi cycle khi thanh ghi R rảnh hoặc `rready = 1`, kiểm vùng, trả R từ thanh ghi đầu ra | `s_ar*`, `s_r*` | CLK-SYS / RST-SYS | `rd_active_q`, `rid_issue_q`, `r_err_q`, `raddr_q`, `rcnt_q`; thanh ghi R: `rvalid_q`, `rid_q`, `rresp_q`, `rlast_q`, `rerr_q`, `rdata_q` |
| Mảng nhớ | `mem0…mem3[DepthWords]`, mỗi mảng 8 bit (một byte của word); ghi đồng bộ có byte enable (không có khi `ReadOnly = 1`); đọc đồng bộ có enable; khởi tạo `$readmemh` qua mảng tạm `init_words` | – | CLK-SYS | Nội dung nhớ (không reset) |

## Block diagram

![axi_mem — vẽ cho đồ án từ rtl/axi_mem/axi_mem.sv (nguồn docs/ip/axi_mem/axi_mem_block.dgm.yml)](axi_mem_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. **Ghi:** `awready = !wr_active_q && !bvalid_q`. Sau AW, `wready = 1` và mỗi beat W được ghi ngay trong cycle nhận (`mem_we`), địa chỉ tăng một word. Beat cuối (`wcnt_q = 0`) hạ `wr_active_q`, nâng `bvalid_q`; B giữ tới `bready`; sau đó AW kế được nhận. Không dùng `wlast`.
2. **Đọc:** `arready = !rd_active_q`. Mỗi cycle có `rd_adv = !rvalid_q || rready` và đường đọc đang chạy, mảng nhớ đọc word tại `raddr_q` vào `rdata_q` đồng thời `rvalid_q`, `rid_q`, `rresp_q`, `rlast_q` được nạp; địa chỉ tăng một word. Khi `rd_adv = 0` mọi thứ giữ nguyên (master đang chặn). Beat cuối hạ `rd_active_q`, cho phép AR kế được nhận ngay cả khi beat cuối còn nằm trong thanh ghi R.
3. **Lỗi:** beat lỗi (loại burst lạ, ROM, ngoài vùng) vẫn đi qua cùng đường, với `rerr_q = 1` làm `rdata` bằng 0 và mã lỗi đúng; beat lỗi ghi không đổi mảng nhớ.

Mã phản hồi mỗi beat (độ ưu tiên từ trên xuống): lỗi mức giao dịch (ROM ghi, burst/size lạ) = `SLVERR`; địa chỉ ngoài vùng = `DECERR`; còn lại `OKAY`. B giữ mã lỗi đầu tiên trong burst.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `wready = wr_active_q`: W không được nhận khi chưa có AW | Bộ giám sát (`B trước khi đủ W`); mutant M16, M23 |
| INV-002 | `rvalid`/`bvalid` đã lên thì giữ cùng payload tới khi ready | Bộ giám sát ổn định B/R; TEST-MEM9, MEM11 |
| INV-003 | Mảng nhớ chỉ đổi khi một beat W hợp lệ được nhận (không lỗi, trong vùng) | TEST-MEM7, MEM8, ROM2; mutant M15 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-AXI | AXI4 slave, địa chỉ và dữ liệu 32 bit, tiền tố `s_` | Slave | Vào/ra | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/axi_mem/axi_mem.sv`; tên cổng cùng quy ước với `axi_xbar` (phía `s_*` một master) và `axi_apb_bridge`. Kênh AXI: AW (`s_awvalid_i`, `s_awready_o`, `s_awid_i`, `s_awaddr_i`, `s_awlen_i`, `s_awsize_i`, `s_awburst_i`, `s_awlock_i`, `s_awcache_i`, `s_awprot_i`), W (`s_wvalid_i`, `s_wready_o`, `s_wdata_i`, `s_wstrb_i`, `s_wlast_i`), B (`s_bvalid_o`, `s_bready_i`, `s_bid_o`, `s_bresp_o`), AR (như AW với `ar`), R (`s_rvalid_o`, `s_rready_i`, `s_rid_o`, `s_rdata_o`, `s_rresp_o`, `s_rlast_o`).

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `s_awvalid_i`, `s_awid_i`, `s_awaddr_i`, `s_awlen_i`, `s_awsize_i`, `s_awburst_i` | vào | 1, `IdWidth`, 32, 8, 3, 2 | Yêu cầu ghi; dùng: ID, `addr[23:2]`, `len`, `size`, `burst` | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |
| `s_awlock_i`, `s_awcache_i`, `s_awprot_i` (và `ar*`) | vào | 1, 4, 3 | Bỏ qua (chỉ để nối dây thuận tiện với `axi_xbar`) | CLK-SYS | Giao thức | – | – | Mọi |
| `s_awready_o` | ra | 1 | Nhận AW | CLK-SYS | Giao thức | 1 | Tổ hợp từ trạng thái | Mọi |
| `s_wvalid_i`, `s_wdata_i`, `s_wstrb_i` | vào | 1, 32, 4 | Dữ liệu ghi; `wlast` bỏ qua | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |
| `s_wready_o` | ra | 1 | Nhận beat W | CLK-SYS | Giao thức | 0 | Từ thanh ghi | Mọi |
| `s_bvalid_o`, `s_bid_o`, `s_bresp_o` | ra | 1, `IdWidth`, 2 | Phản hồi ghi | CLK-SYS | Giao thức | 0 | Từ thanh ghi | Mọi |
| `s_bready_i` | vào | 1 | Master nhận B | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |
| `s_arvalid_i`, `s_arid_i`, `s_araddr_i`, `s_arlen_i`, `s_arsize_i`, `s_arburst_i` | vào | như AW | Yêu cầu đọc | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |
| `s_arready_o` | ra | 1 | Nhận AR | CLK-SYS | Giao thức | 1 | Từ thanh ghi | Mọi |
| `s_rvalid_o`, `s_rid_o`, `s_rdata_o`, `s_rresp_o`, `s_rlast_o` | ra | 1, `IdWidth`, 32, 2, 1 | Dữ liệu đọc; `rdata` = 0 ở beat lỗi | CLK-SYS | Giao thức | `valid` = 0 | Từ thanh ghi (và một cổng AND cho `rdata`) | Mọi |
| `s_rready_i` | vào | 1 | Master nhận R; nối tổ hợp vào enable của đọc mảng nhớ | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |

## Hành vi giao thức

- `bvalid`/`rvalid` và payload từ thanh ghi nên ổn định tới ready. `awready` phụ thuộc tổ hợp vào trạng thái nội bộ (không vào `awvalid`).
- Nội dung `rdata` trước beat R đầu tiên có thể không xác định (mảng nhớ chưa đọc); chỉ hợp lệ khi `rvalid = 1`.
- Đọc và ghi cùng word cùng cycle: dữ liệu đọc cũ hoặc mới (ASM-003).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Crossbar | Cổng `s_*` nối vào `m_*` của `axi_xbar` với `IdWidth = IdWidth_xbar + $clog2(NumMasters)` (6 trong SoC: 4 + 2). Địa chỉ nguyên được chuyển tới; khối dùng 24 bit thấp, vùng của slave **PHẢI** không lớn hơn 16 MB. | Đã chốt |
| Vùng địa chỉ | `DepthWords × 4` **NÊN** bằng kích thước vùng giải mã của `axi_xbar` hoặc nhỏ hơn; phần vùng ngoài `DepthWords` trả `DECERR` từ chính khối. | Đã chốt |
| Burst | Master **PHẢI** dùng INCR, size 4 byte, burst không vượt biên 4 KB (chuẩn AXI). Burst vượt biên 4 KB không bị khối phát hiện. | Đã chốt |
| ROM | `InitFile` là đường dẫn tới file hex tính từ thư mục chạy tool; ảnh bootloader sinh bởi flow firmware (ngoài phạm vi IP). | Đã chốt |
| Reset | Reset cùng reset của crossbar. Nội dung mảng nhớ không đổi qua reset. | Đã chốt |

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
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Thanh ghi điều khiển; **không** gồm mảng nhớ và thanh ghi dữ liệu đọc `rdata_q` | Đồng bộ với CLK-SYS ở mức hệ thống | Mọi `valid` = 0, không giao dịch đang chạy |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `DepthWords` | Số word 32 bit | 2048 | 1…2^22 | word | – | Kích thước mảng nhớ và vùng hợp lệ, độ rộng chỉ số `AddrBits = $clog2(DepthWords)`; số M9K |
| `IdWidth` | Độ rộng ID AXI | 4 | ≥ 1 | bit | – | Độ rộng `*id*` và thanh ghi ID |
| `ReadOnly` | ROM | 0 | 0, 1 | – | – | 1: không có cổng ghi mảng nhớ; mọi ghi trả `SLVERR` |
| `InitFile` | File hex khởi tạo | `""` | Đường dẫn hoặc rỗng | – | `DepthWords ≤ 5000` khi dùng trên Quartus | `$readmemh` lúc elaborate/cấp nguồn; rỗng thì không khởi tạo. Runner cocotb chuyển giá trị chuỗi nguyên văn nên YAML phải kèm dấu nháy kép |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `waddr_q`, `raddr_q` | 22 | Chỉ số word = `addr[23:2]` | Bit `[31:24]` và `[1:0]` bị bỏ | Cuộn vòng sau 16 MB (không xảy ra vì có kiểm vùng) |
| `wcnt_q`, `rcnt_q` | 8 | Số beat còn lại − 1, 0…255 | – | Dừng ở 0 |
| `bresp`/`rresp` | 2 | `2'b00` OKAY, `2'b10` SLVERR, `2'b11` DECERR | – | – |
| `wstrb` | 4 | Một bit mỗi byte, little-endian | – | – |
| Kiểm vùng | 23 | `{1'b0, chỉ_số} < DepthWords` | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

| Trạng thái | Ý nghĩa | Chuyển tiếp |
|---|---|---|
| Ghi rảnh (`!wr_active_q && !bvalid_q`) | `awready = 1` | AW → ghi hoạt động |
| Ghi hoạt động (`wr_active_q`) | `wready = 1`, nhận từng beat W | `wcnt_q = 0` → chờ B |
| Chờ B (`bvalid_q`) | `bvalid = 1` | `bready` → ghi rảnh |
| Đọc rảnh (`!rd_active_q`) | `arready = 1` | AR → đọc hoạt động |
| Đọc hoạt động (`rd_active_q`) | Phát địa chỉ mỗi cycle khi `rd_adv` | `rcnt_q = 0` ở một lần phát → đọc rảnh (beat cuối còn trong thanh ghi R) |
| Thanh ghi R đầy (`rvalid_q`) | `rvalid = 1` | `rready` → rỗng hoặc nạp beat kế |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Ghi | AW rồi `len + 1` beat W | Ghi theo byte enable; tích lỗi | B (`OKAY`, `SLVERR`, `DECERR`) | `len + 1` cycle W (khi `wvalid` liên tục), rồi B ở cycle kế |
| OP-002 Đọc | AR | `len + 1` lần đọc mảng nhớ | `len + 1` beat R | R đầu 2 cycle sau AR, các beat kế mỗi cycle |
| OP-003 Giao dịch lỗi | ROM, burst/size lạ, ngoài vùng | Như OP-001/002 nhưng không đổi mảng nhớ | `SLVERR`/`DECERR` | Như trên |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-002 | Burst đọc 4 beat không back-pressure | `s_ar*`, `s_r*` | TBD-003 (chưa vẽ); độ trễ 2 cycle và 1 beat/cycle đo bằng TEST-MEM4 |

## Phân xử, đệm và thông lượng

Hai đường độc lập, không phân xử. Mỗi đường một giao dịch tại một thời điểm (không outstanding): `awready` thấp khi một ghi còn hoạt động hoặc B chưa được nhận; `arready` thấp khi một đọc còn đang phát địa chỉ. Thông lượng trong burst 1 beat/cycle mỗi hướng. Khe giữa hai burst đọc liên tiếp ≤ 2 cycle (TEST-MEM4). Master có thể gửi AR hoặc AW kế tiếp trước khi giao dịch cũ hoàn tất nhưng sẽ bị giữ `ready` thấp.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | Hiện thực |
|---|---|---|---|---|---|---|---|
| MEM-ARRAY | SRAM/ROM đồng bộ | `DepthWords` × 32, tách thành bốn mảng 8 bit | 1 ghi (không có khi `ReadOnly = 1`) + 1 đọc, cùng clock | 1 cycle (thanh ghi đầu ra của M9K) | Byte (`wstrb`) | `InitFile` hoặc không khởi tạo; không bị reset | FPGA: M9K (`ramstyle = "M9K, no_rw_check"`); ASIC: để sau (OpenRAM, D28) |

Quartus chỉ suy ra M9K có byte enable từ dạng bốn mảng 8 bit (mỗi mảng một lát byte, địa chỉ đọc/ghi riêng). Dạng một mảng 32 bit ghi từng lát cắt byte (`mem[a][7:0] <= …`) **không** được nhận ra: `quartus_map` chạy quá 13 phút với 16384 word và quá 100 giây với 1024 word (thử trên bản đầu của RTL và trên một module tối thiểu), nên RTL không dùng dạng đó. Thuộc tính `no_rw_check` cho phép Quartus bỏ logic bypass khi đọc và ghi cùng word; hành vi trong mô phỏng là dữ liệu cũ.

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
| ERR-001 | `ReadOnly = 1` và có ghi | B `SLVERR` sau đủ W; không đổi nội dung | Không | Không cần | Không áp dụng |
| ERR-002 | `AxBURST` khác INCR hoặc `AxSIZE` khác 2 | `SLVERR`; đọc: `len + 1` beat dữ liệu 0 | Không | Không cần | Không áp dụng |
| ERR-003 | Beat có `addr[23:2] >= DepthWords` | `DECERR`; đọc: dữ liệu 0; ghi: bỏ | Không | Không cần | Không áp dụng |
| ERR-004 | Burst vượt biên 4 KB | Không phát hiện: hành vi theo địa chỉ cuộn (chuẩn AXI cấm) | Không | Master phải tránh | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh` (cấu hình `axi_mem_sram`, `axi_mem_rom`), chi tiết phân cấp ở `results/syn_fpga/axi_mem_sram_hier.txt` và `axi_mem_rom_hier.txt`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | **141,52 MHz** (`axi_mem_sram`) — đạt, dư 2,8 lần | Cứng (REQ-PPA-001) |
| PPA-002 | M9K | Mảng nhớ trong M9K | `DepthWords = 16384`, `ReadOnly = 0` | Quartus fit | **64 M9K** (524288 bit nhớ = 4 mảng × 16 M9K; 14,8% của 432 khối), 151 LE, 88 FF; bốn khối `altsyncram` chỉ tốn 13 LE (giải mã byte enable), phần còn lại là điều khiển — đạt | Cứng (REQ-PPA-002) |
| PPA-003 | Diện tích ROM | Nhỏ | `DepthWords = 2048`, `ReadOnly = 1`, không `InitFile` | Quartus fit | 106 LE, 83 FF, **0 bit nhớ, 0 M9K**: không có `InitFile` và không có cổng ghi nên Quartus loại bỏ mảng nhớ (dữ liệu đọc bị coi là hằng). Số này **không đại diện** cho ROM thật; ROM thật cần `InitFile` (khi đó 2048 word × 32 bit = 65536 bit, dự kiến 8 M9K; một lần chạy trước trên bản RTL cũ có zero-init cho 8 M9K, nhưng không còn khớp RTL hiện tại và chưa chạy lại với `InitFile`) | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=axi_mem` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng. Không có waiver (`lint/axi_mem.vlt` chỉ ghi chú). Điều khiển dùng `always_ff` có cờ `_q`; không phải FSM `enum` nên không tách hai process (hai nhóm cờ độc lập đơn giản).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `axi_mem` | Toàn bộ khối | Top | CLK-SYS / RST-SYS | IF-AXI |

## Giả định tổng hợp

Không latch; reset bất đồng bộ cho điều khiển; bốn mảng nhớ và `rdata_q` không reset để Quartus suy ra M9K (đọc có clock enable, ghi có byte enable). `initial` chỉ nạp khi có `InitFile`: `$readmemh` vào `init_words` rồi một vòng `for` chép sang bốn mảng byte (Quartus dùng làm giá trị khởi tạo M9K). Quartus giới hạn vòng lặp hằng 5000 lần nên `InitFile` chỉ dùng được với `DepthWords ≤ 5000` (đã thử vòng zero-init cho mảng 16384 word: lỗi 10106). Khi `ReadOnly = 1` mà không có `InitFile`, mảng nhớ không có cổng ghi và không có dữ liệu nên Quartus loại bỏ hoàn toàn (xem PPA-003): ROM thật **PHẢI** có `InitFile`.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

`AxiMaster` của `cocotbext-axi` 0.1.28 (D96) lái thẳng top `axi_mem` (không cần wrapper: lớp `Dut` trong `dv/axi_mem/axi_mem_common.py` ánh xạ tên `s_axi_*` của thư viện sang cổng `s_*_i/_o`; Icarus 13 không chuyển được tham số string xuống module con nên wrapper không dùng được). Mô hình tham chiếu là mảng byte Python trong testbench. Bộ giám sát giao thức (`Monitor`) chạy trong mọi test và kiểm độc lập với master: `rid`/`bid` khớp thứ tự AR/AW, `rlast` đúng, B không đến trước đủ W, B/R ổn định khi chờ ready, không có R/B khi chưa có yêu cầu; đồng thời ghi lại cycle của AR và các beat R để kiểm độ trễ và thông lượng.

Ba bench dùng chung top `axi_mem`: `ram` (ReadOnly = 0, ba cấu hình), `rom` (ReadOnly = 1 có `InitFile`), `init` (RAM có `InitFile`). Mảng nhớ giữ nội dung qua reset và qua các test trong cùng một lần mô phỏng, nên các test RAM mở đầu bằng việc ghi lại toàn bộ bộ nhớ (hàm `setup(wipe=True)`).

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-MEM1 | REQ-FUNC-001, 002 | `test_mem1_single_rw`: 60 ghi rồi đọc lại word ngẫu nhiên, rồi đọc toàn bộ nhớ | Khớp mô hình | Ngẫu nhiên | ram: ba cấu hình |
| TEST-MEM2 | REQ-FUNC-001 | `test_mem2_byte_strobes`: ghi 1, 2, 3, 7, 9, 13 byte ở các lệch (strobe lẻ, địa chỉ đầu/cuối không căn); đọc địa chỉ đầu không căn | Chỉ byte có strobe đổi | Có định hướng | như trên |
| TEST-MEM3 | REQ-FUNC-001, REQ-PERF-001 | `test_mem3_write_burst`: burst ghi 1, 2, 3, 4, 8, 16, 17, 64, 255, 256 beat vào nền dữ liệu ngẫu nhiên | Dữ liệu đúng, word kề không đổi; burst 256 beat ≤ 268 cycle | Biên | như trên |
| TEST-MEM4 | REQ-FUNC-002, REQ-PERF-001, 002 | `test_mem4_read_burst`: burst đọc 1, 2, 3, 16, 17, 255, 256 beat; ba burst 16 beat liên tiếp | Độ trễ 2 cycle; R liên tiếp mỗi cycle; khe giữa hai burst ≤ 2 cycle | Biên, định lượng | như trên |
| TEST-MEM5 | REQ-FUNC-008 | `test_mem5_concurrent_rw`: burst ghi và burst đọc (256 hoặc 128 beat) ở hai vùng cùng lúc, 3 lần | Dữ liệu đúng; tổng < 1,5 × số beat + 12 cycle | Song song | như trên |
| TEST-MEM6 | REQ-FUNC-003 | `test_mem6_ids_outstanding`: 24 ghi và 24 đọc cùng lúc, ID ngẫu nhiên phủ `IdWidth` bit | Dữ liệu đúng; bộ giám sát kiểm ID, thứ tự | Ngẫu nhiên | như trên |
| TEST-MEM7 | REQ-FUNC-006 | `test_mem7_out_of_range`: word cuối trong vùng; địa chỉ ngay sau vùng và xa; burst vắt qua biên (khi biên không trùng 4 KB) | `DECERR`, đọc dữ liệu 0, ghi bị bỏ; beat trong vùng `OKAY` | Biên | như trên |
| TEST-MEM8 | REQ-FUNC-005 | `test_mem8_unsupported_burst`: FIXED, WRAP (2, 4, 16 beat), size 1 và 2 byte, đọc và ghi | `SLVERR` từng beat, bộ nhớ không đổi; giao dịch sau chạy bình thường | Có định hướng | như trên |
| TEST-MEM9 | REQ-IF-001, REQ-FUNC-008 | `test_mem9_backpressure`: pause 40% AW, W, B, AR, R; ghi/đọc tuần tự rồi đồng thời | Đúng dữ liệu và ID | Ngẫu nhiên | như trên |
| TEST-MEM10 | REQ-RST-001, REQ-FUNC-007 | `test_mem10_reset_midflight`: reset giữa burst đọc và ghi | B/R về nghỉ; `awready = arready = 1`; nội dung trước reset còn | Có định hướng | như trên |
| TEST-MEM11 | REQ-IF-001 | `test_mem11_w_aw_order_and_b_stall`: AW chậm 12 cycle sau W; B bị chặn 50 cycle với hai ghi liền; R bị chặn 7/9 cycle | Đúng dữ liệu; B giữ; AW kế chờ | Có định hướng | như trên |
| TEST-ROM1 | REQ-FUNC-002, 007, REQ-PERF-001, 002 | `test_rom1_init_read`: đọc từng word và một burst 256 word | Khớp `init.hex`; độ trễ 2, R liên tiếp | Biên | CFG-ROM |
| TEST-ROM2 | REQ-FUNC-004 | `test_rom2_write_slverr`: ghi 1, 3, 16, 64 beat và 3 byte lẻ | B `SLVERR`; nội dung không đổi | Có định hướng | CFG-ROM |
| TEST-ROM3 | REQ-FUNC-004, 006 | `test_rom3_out_of_range`: đọc và ghi ngoài vùng; word cuối | Đọc `DECERR` dữ liệu 0; ghi `SLVERR` | Biên | CFG-ROM |
| TEST-ROM4 | REQ-IF-001, REQ-FUNC-005 | `test_rom4_backpressure_unsupported`: pause ngẫu nhiên; FIXED, WRAP | Đúng dữ liệu; `SLVERR` | Ngẫu nhiên | CFG-ROM |
| TEST-INI1 | REQ-FUNC-007 | `test_ini1_init_read`: đọc toàn bộ nhớ (chạy đầu tiên trong mô phỏng) | Khớp `init.hex` | Có định hướng | CFG-INI |
| TEST-INI2 | REQ-FUNC-001, 007 | `test_ini2_overwrite_partial`: ghi đè byte lẻ và burst lên nội dung khởi tạo | Phần còn lại giữ nguyên | Có định hướng | CFG-INI |
| TEST-INI3 | REQ-FUNC-007 | `test_ini3_reset_keeps_content`: reset sau khi ghi đè | Nội dung còn nguyên, không quay về `init.hex` | Có định hướng | CFG-INI |

## Mô hình tham chiếu và vector chính thức

Mô hình là mảng byte Python trong testbench, dữ liệu khởi tạo `dv/axi_mem/init.hex` do `dv/axi_mem/gen_init_hex.py` sinh từ công thức trong `axi_mem_common.init_word()`; `AxiMaster` của `cocotbext-axi` viết độc lập với RTL. Không có vector chính thức cho bộ nhớ.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA/formal cho `axi_mem` (TBD-004); kiểm giao thức nằm trong bộ giám sát Python của DV; chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/axi_mem/axi_mem_mutants.yml`; chạy `make mutate IP=axi_mem` (bench `ram`: cấu hình w1024id6, w1000id1; bench `rom`: rom256; Icarus). Cột cuối là số test PASS/FAIL của cấu hình đầu tiên theo đầu ra của lệnh. Kết quả: **25/25 mutant bị bắt, 0 lọt** (M1…M24 một lần chạy đầy đủ, M20 và M25 chạy lại riêng sau khi sửa chuỗi `from` theo cấu trúc mảng nhớ mới).

| Mã | Lỗi cài vào | Bench | Test bắt được |
|---|---|---|---|
| M1 | `wstrb` byte 2 bị bỏ qua | ram | 1P/10F |
| M2 | Địa chỉ ghi không tăng | ram | 0P/11F |
| M3 | Địa chỉ đọc không tăng | ram | 0P/11F |
| M4 | `rlast` lệch một beat | ram | 0P/11F |
| M5 | `rid` không được giữ | ram | 0P/11F |
| M6 | `bid` không được giữ | ram | 0P/11F |
| M7 | ROM không trả `SLVERR` khi ghi | rom | 0P/4F |
| M8 | Ghi ngoài vùng trả `SLVERR` thay vì `DECERR` | ram | 6P/5F |
| M9 | Đọc ngoài vùng trả `OKAY` | ram | 6P/5F |
| M10 | Kiểm vùng ghi dùng `<=` | ram | 6P/5F |
| M11 | Kiểm vùng đọc dùng `<=` | ram | 6P/5F |
| M12 | Đọc FIXED/WRAP không bị từ chối | ram | 7P/4F |
| M13 | Ghi size khác 4 byte không bị từ chối | ram | 7P/4F |
| M14 | Dữ liệu beat lỗi không bị che về 0 | ram | 6P/5F |
| M15 | Beat ghi ngoài vùng vẫn ghi mảng nhớ | ram | 6P/5F |
| M16 | Nhận AW khi B còn treo | ram | 10P/1F |
| M17 | Mảng nhớ tiến khi `rready` thấp | ram | 8P/3F |
| M18 | Mất thông lượng burst đọc | ram | 0P/11F |
| M19 | Nhận AR khi đường đọc còn bận | ram | 2P/9F |
| M20 | `InitFile` không được chép vào mảng nhớ | rom | 0P/4F |
| M21 | B không tích lỗi đầu tiên | ram | 6P/5F |
| M22 | Đọc FIXED/WRAP không báo lỗi trên mã trả về | ram | 7P/4F |
| M23 | Burst ghi kết thúc sớm một beat | ram | 0P/11F |
| M24 | Byte 3 ghi nhầm dữ liệu của byte 2 | ram | 0P/11F |
| M25 | `InitFile` đảo thứ tự byte khi chép | rom | 0P/4F |

## Kết quả

Nguồn: `results/sim/axi_mem/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-19 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | ram | Icarus 13.0 | w1024id6, w1000id1, w2048id4 (11 test mỗi cấu hình) | 11 × 3 | 0 |
| full | ram | Verilator 5.054 | w1024id6, w1000id1, w2048id4 | 11 × 3 | 0 |
| full | rom | Icarus 13.0 và Verilator 5.054 | rom256 (4 test) | 4 × 2 | 0 |
| full | init | Icarus 13.0 và Verilator 5.054 | ini256 (3 test) | 3 × 2 | 0 |
| mutation | ram, rom | Icarus 13.0 | w1024id6 (ram), rom256 (rom) | 25/25 mutant bị bắt | 0 lọt |

Lint (`make lint IP=axi_mem`): sạch ở cả 4 bước (Verilator `-Wall`, iverilog elaborate, Verible lint, Verible format).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97) |
| BIST bộ nhớ | Không áp dụng ở phiên bản FPGA |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27) | `derive_clock_uncertainty` | Một nhóm | `fpga/de0-nano/synth_ip/<tên>.sdc` (sinh tự động) |

## Ngân sách timing giao tiếp

Đầu ra B, R lấy trực tiếp từ thanh ghi (riêng `rdata` qua một cổng AND với `rerr_q`). `awready` và `arready` là hàm của thanh ghi trạng thái. Đường vào dài nhất theo thiết kế là `s_rready_i` → `rd_adv` → clock enable của thanh ghi R và của cổng đọc mảng nhớ (fan-out tới thanh ghi R và 64 M9K với SRAM 64 KB); chưa phân tích đường tới hạn trong báo cáo STA (TBD-006). Fmax đo được ở PPA-001.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | M9K cho mảng nhớ; mỗi M9K ở chế độ 8 bit dữ liệu chứa 8192 bit nên 64 KB cần 64 khối (không phải 57 như khi dùng đủ 9216 bit/khối), đúng với kết quả PPA-002 |
| ASIC | Hoãn (D97); sẽ thay mảng nhớ bằng macro SRAM hoặc flop sau |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | Không kiểm quyền (`AxPROT` bỏ qua). ROM chỉ đọc bằng cấu trúc (không có cổng ghi) nên firmware lỗi không ghi đè được BootROM | REQ-FUNC-004 |
| Độ tin cậy | Truy cập lỗi trả `SLVERR`/`DECERR` thay vì treo; không ECC | REQ-FUNC-005, 006 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `g_write_port`, `waddr_q`, `wcnt_q` | TEST-MEM1…3, INI2; M1, M2, M23 | Mô phỏng, mutation | Ram, init | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-002 | Đường đọc, `rlast_q` | TEST-MEM1, MEM4, ROM1; M3, M4 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-003 | `bid_q`, `rid_q` | Bộ giám sát, TEST-MEM6; M5, M6 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-004 | `w_err_q`, `g_write_port` | TEST-ROM2…4; M7 | Mô phỏng, mutation | CFG-ROM | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-005 | `w_unsupported`, `r_unsupported` | TEST-MEM8, ROM4; M12, M13, M22 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-006 | `w_in_range`, `r_in_range`, `w_beat_resp`, `r_beat_resp` | TEST-MEM7, ROM3; M8…M11, M14, M15, M21 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-007 | `initial` | TEST-ROM1, INI1, INI3, MEM10; M20 | Mô phỏng, mutation | Rom, init | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-FUNC-008 | Hai đường độc lập | TEST-MEM5, MEM9; M16, M19 | Mô phỏng, mutation | Ram | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-IF-001 | Thanh ghi B, R; `rd_adv` | Bộ giám sát, TEST-MEM9, MEM11, ROM4; M17 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-PERF-001 | `rd_adv`, `wready` | TEST-MEM3, MEM4, ROM1; M18 | Mô phỏng, mutation | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-PERF-002 | Thanh ghi R | TEST-MEM4, ROM1 | Mô phỏng | Mọi | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-RST-001 | Thanh ghi điều khiển | TEST-MEM10 | Mô phỏng | Ram | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-CFG-001 | Tham số | Ba bench, bảy cấu hình | Mô phỏng, tổng hợp | Xem CFG | PASS (`results/sim/axi_mem/summary.csv`) |
| REQ-PPA-001 | Toàn khối | PPA-001 | Tổng hợp Quartus | CFG-SRAM | Đạt: 141,52 MHz (`results/syn_fpga/ip_summary.csv`) |
| REQ-PPA-002 | `mem` | PPA-002 | Tổng hợp Quartus | CFG-SRAM | Đạt: 64 M9K, mảng nhớ chỉ 13 LE giải mã (`results/syn_fpga/axi_mem_sram_hier.txt`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Master dùng INCR, size 4 byte, burst không vượt biên 4 KB | Khối không kiểm biên 4 KB | Đã chốt |
| ASM-003 | Giả định | Đọc và ghi cùng word cùng cycle cho dữ liệu cũ hoặc mới (`no_rw_check`) | Không có thứ tự giữa kênh đọc và ghi theo AXI | Đã chốt |
| D77 | Quyết định | Nguồn khởi động FPGA là ROM trong M9K nạp `.hex` | Lý do có `InitFile` | Đã chốt |
| D84 | Quyết định | Ibex nối AXI qua cầu OBI→AXI | Khối là slave cho cổng lệnh và dữ liệu | Đã chốt |
| D89, D94 | Quyết định | DMA đọc burst INCR tối đa 16 beat từ SRAM | Yêu cầu thông lượng 1 beat/cycle | Đã chốt |
| D93 | Quyết định | Crossbar trả `SLVERR`/`DECERR` cho lỗi, ID slave rộng thêm `$clog2(NumMasters)` | Quy ước mã lỗi và `IdWidth` của khối | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-001 | Chưa quyết | Đối chiếu từng điều khoản IHI 0022 | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-002 | Chưa quyết | Tải hướng dẫn suy ra RAM của Quartus vào `docs/references/` | Dẫn chứng REF-003 | Trước khi nộp báo cáo |
| TBD-003 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-004 | Chưa quyết | SVA/formal cho khối | Kiểm chứng | Nếu cần |
| TBD-005 | Chưa quyết | Quyết định chính thức (ghi `notes/decisions.md`) cho FIXED/WRAP = `SLVERR`, ngoài vùng = `DECERR`, kết thúc burst ghi theo `AxLEN` | Hành vi giao diện | Chờ người dùng chốt; tài liệu này ghi hành vi đã hiện thực |
| TBD-006 | Chưa quyết | Đọc đường tới hạn trong báo cáo STA của `axi_mem_sram` và đo ROM có `InitFile` | Hiệu năng | Khi ghép SoC |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| M9K | Khối nhớ 9 Kbit của Cyclone IV E |
| INCR / FIXED / WRAP | Loại burst AXI (`AxBURST` = 1, 0, 2) |
| `DECERR` | Mã phản hồi `2'b11`: không có slave ở địa chỉ này (ở đây: ngoài vùng bộ nhớ) |
| `SLVERR` | Mã phản hồi `2'b10`: slave báo lỗi (ở đây: ghi ROM, burst lạ) |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D77, D84, D89, D93, D94, D97 trong `notes/decisions.md`.
