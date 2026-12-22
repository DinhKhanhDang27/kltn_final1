---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "prim_fifo_sync"
subtitle: "FIFO đồng bộ một clock, first-word-fall-through, valid/ready, suy ra khối nhớ M9K"
doc_id: "BLK-FIFOSYNC-001"
version: "1.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "prim_fifo_sync"
ip_version: "0.1.0"
ip_status: "verified"
manifest: "rtl/prim_fifo_sync/prim_fifo_sync.yml"
landscape: true
revisions:
  - version: "1.0"
    date: "2026-12-14"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho primitive prim_fifo_sync (D39)"
  - version: "1.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Vẽ lại sơ đồ khối bằng util/diagram (D82)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của primitive `prim_fifo_sync`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-F*` test của bench `fifo` · `P*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`prim_fifo_sync` là FIFO đồng bộ một clock dùng chung trong SoC. Nó đệm dữ liệu giữa bên ghi và bên đọc chạy cùng clock, trả phần tử đầu ngay ở đầu ra (first-word-fall-through) và dùng bắt tay valid/ready. Bộ nhớ được viết theo kiểu để Quartus suy ra khối M9K, nên FIFO 4 KB (32 bit × 1024) chỉ tốn 4 khối nhớ chứ không tốn hàng nghìn LE.

Hành vi quan sát được:

- Phần tử đọc ra đúng thứ tự và đúng giá trị đã ghi; không mất, không trùng.
- `wready_o = 0` khi FIFO đầy; lần ghi khi đầy bị bỏ. `rvalid_o = 1` khi đã có phần tử sẵn sàng.
- Phần tử đầu luôn nằm ở `rdata_o` khi `rvalid_o = 1`, không cần cấp lệnh đọc trước.
- Độ trễ từ lần ghi tới `rvalid_o` đúng 2 cycle; thông lượng liên tục 1 phần tử/cycle.
- `clr_i` xóa toàn bộ nội dung trong 1 cycle.

**Bao gồm:** bộ nhớ, hai con trỏ, cờ đầy/rỗng, số phần tử, xóa đồng bộ. **Không bao gồm:** hai miền clock (FIFO bất đồng bộ), ECC/parity, cờ gần đầy/gần rỗng, đọc/ghi nhiều phần tử mỗi cycle. Người dùng đầu tiên là `sha256_cluster` (FIFO vào của từng lane và FIFO kết quả, D39).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256 (FPGA và ASIC) |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7), suy ra M9K; ASIC: SKY130 sky130_fd_sc_hd (D13), bộ nhớ là mảng flip-flop hoặc macro OpenRAM thay thế (TBD-001) |
| Chế độ hoạt động và tải | Luồng liên tục tới 1 phần tử/cycle ở 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | Không có; dữ liệu đi qua có thể là dữ liệu cần băm, không phải bí mật |
| Phụ thuộc bên ngoài | Không |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | FIFO thứ tự vào trước ra trước, valid/ready | Bắt buộc | Luôn có | REQ-FUNC-001, 002 |
| FEAT-002 | Đầu ra first-word-fall-through, độ trễ ghi → đọc cố định | Bắt buộc | Luôn có | REQ-FUNC-003 |
| FEAT-003 | Số phần tử `depth_o` | Bắt buộc | Luôn có | REQ-FUNC-004 |
| FEAT-004 | Xóa đồng bộ `clr_i` | Bắt buộc | Luôn có | REQ-FUNC-005 |
| FEAT-005 | Suy ra khối nhớ M9K | Bắt buộc | FPGA | REQ-PPA-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | FIFO vào của lane SHA-256: dispatcher đẩy hết một đoạn 4 KB rồi chuyển lane khác | Đệm 1 đoạn video | 32 bit × 1024 | Mất hoặc đổi chỗ dữ liệu → digest sai, chữ ký video sai | REQ-FUNC-001, 002 | D27, D39 |
| FEAT-002 | Nối thẳng với engine dùng AXI4-Stream mà không cần lệnh đọc | Dữ liệu sẵn sàng ở đầu ra | Độ trễ cố định 2 cycle | Engine đọc sai phần tử hoặc kẹt | REQ-FUNC-003 | REF-001 |
| FEAT-004 | `SOFT_RST` của cluster, hủy message đang dở | Xóa FIFO trong 1 cycle | 1 cycle | Dữ liệu cũ lẫn vào message mới | REQ-FUNC-005 | D39 |
| FEAT-005 | 4 FIFO × 4 KB cho 4 lane | Ít LE, nhiều bit nhớ | 4 M9K mỗi FIFO | Hàng chục nghìn LE nếu bộ nhớ rơi vào LE | REQ-PPA-001 | REF-002, D39 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0051 Issue B, AMBA AXI-Stream Protocol; `docs/references/specs/IHI0051B_amba_axi_stream_protocol_spec.pdf` | Quy tắc bắt tay `TVALID`/`TREADY` | FIFO không phải thiết bị AXIS nhưng dùng cùng quy ước: một lần truyền khi valid và ready cùng bằng 1 |
| REF-002 | Intel Quartus Prime Standard Edition User Guide: Design Recommendations, UG-20175 (2018.09.24, Quartus 18.1); `docs/references/manuals/intel_quartus_design_recommendations/` | §2.4.1.1 đọc đồng bộ; §2.4.1.3 read-during-write; §2.4.1.5 RAM đơn clock old-data | Bản sao 18.1, tool của đồ án là Quartus 24.1: kết luận về M9K phải dựa vào tổng hợp thật (PPA-001) |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (đúng phiên bản đã khai báo) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/prim_fifo_sync/prim_fifo_sync.yml` (D24). Bảng trong tài liệu phải khớp manifest.
5. IP không có thanh ghi.
6. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| Quy ước bắt tay valid/ready của AXI4-Stream | IHI 0051 Issue B | Không phải thiết bị AXIS; hai cổng valid/ready tách biệt | Không dùng `tkeep`, `tlast`, `tuser` | `rvalid_o` chỉ phụ thuộc trạng thái nội bộ, không phụ thuộc `rready_i` (đúng quy tắc không chờ ready); `wready_o` không phụ thuộc `wvalid_i` |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | FIFO **PHẢI** trả các phần tử theo đúng thứ tự ghi và đúng giá trị, không mất và không trùng, qua mọi tổ hợp ghi/đọc, kể cả khi con trỏ quay vòng. | D39 | Mọi cấu hình | Mô phỏng: TEST-F3, TEST-F2; mutant P7, P10, P11 |
| REQ-FUNC-002 | `wready_o` **PHẢI** bằng 0 khi và chỉ khi FIFO chứa đúng `Depth` phần tử; lần ghi khi đầy **PHẢI** bị bỏ và không làm hỏng nội dung. | D39 | Mọi cấu hình | Mô phỏng: TEST-F2, TEST-F3; mutant P1, P2 |
| REQ-FUNC-003 | `rvalid_o` **PHẢI** bằng 1 khi và chỉ khi phần tử đầu đã được ghi cách đây ít nhất 2 cycle; khi `rvalid_o = 1`, `rdata_o` **PHẢI** là phần tử đầu và giữ nguyên cho tới khi được đọc. Sau mỗi lần đọc, phần tử kế tiếp (nếu đã đủ tuổi) **PHẢI** có mặt ở cycle liền sau. | D39; REF-002 §2.4.1.3 | Mọi cấu hình | Mô phỏng: TEST-F3 (so từng cycle); mutant P3, P4, P5 |
| REQ-FUNC-004 | `depth_o` **PHẢI** bằng số phần tử đã ghi trừ số phần tử đã đọc (kể cả phần tử vừa ghi chưa đủ tuổi để đọc), trong dải 0..`Depth`. | D39 | Mọi cấu hình | Mô phỏng: TEST-F3 (so từng cycle); mutant P6 |
| REQ-FUNC-005 | Khi `clr_i = 1`, ở cạnh clock đó FIFO **PHẢI** về rỗng; `clr_i` **PHẢI** ưu tiên hơn ghi và đọc cùng cycle (lần ghi cùng cycle không được giữ lại); sau đó FIFO dùng được ngay. | D39 | Mọi cấu hình | Mô phỏng: TEST-F4, TEST-F3; mutant P8, P9, P12 |
| REQ-IF-001 | Một lần ghi xảy ra khi `wvalid_i = 1` và `wready_o = 1`; một lần đọc xảy ra khi `rvalid_o = 1` và `rready_i = 1`. `wready_o` và `rvalid_o` **PHẢI** không phụ thuộc tổ hợp vào `wvalid_i`, `rready_i` hay `clr_i` cùng cycle. | REF-001 | Mọi cấu hình | Mô phỏng: TEST-F3; kiểm tra mã |
| REQ-CFG-001 | Khi `Depth` không phải lũy thừa của 2 hoặc nhỏ hơn 2, elaboration **PHẢI** dừng với thông báo lỗi. | D39 | Mọi cấu hình | Kiểm tra elaboration bằng Icarus và Verilator với `Depth = 3` và `Depth = 1` (2026-12-14); khối `g_bad_depth` |
| REQ-RST-001 | Sau `rst_ni` về 0, FIFO **PHẢI** rỗng: `depth_o = 0`, `rvalid_o = 0`, `wready_o = 1`. | D22 | Mọi cấu hình | Mô phỏng: TEST-F1 |
| REQ-PERF-001 | Khi bên ghi và bên đọc luôn sẵn sàng và FIFO có `Depth ≥ 8`, FIFO **PHẢI** nhận và trả 1 phần tử mỗi cycle, không có cycle trống ở thông lượng ổn định. | D39 | Mọi cấu hình với `Depth ≥ 8` | Mô phỏng: TEST-F5 |
| REQ-PPA-001 | Trên FPGA, cấu hình `Width = 32`, `Depth = 1024` **PHẢI** được tổng hợp vào khối nhớ M9K (không phải LE) và dùng không quá 4 khối. | REF-002; D39 | FPGA, `Width = 32`, `Depth = 1024` | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-W8D2 | FEAT-001…004 | FEAT-005 (quá nhỏ) | 8 bit × 2 | Biên: độ sâu nhỏ nhất, con trỏ quay vòng liên tục | Mô phỏng Icarus + Verilator, mutation |
| CFG-W32D16 | FEAT-001…005 | Không có | 32 bit × 16 | Kích thước điển hình, FIFO kết quả | Như trên, tổng hợp |
| CFG-W32D1024 | FEAT-001…005 | Không có | 32 bit × 1024 | FIFO vào 4 KB của lane (D39) | Như trên, tổng hợp |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Con trỏ ghi/đọc (`wptr_q`, `rptr_q`) | Đếm số phần tử đã ghi/đã đọc, rộng `$clog2(Depth)+1` bit; hiệu hai con trỏ là số phần tử | `wr_en`, `rd_en`, `clr_i` | CLK-SYS / RST-SYS | 2 × `$clog2(Depth)+1` bit |
| `wptr_vis_q` | `wptr_q` trễ 1 cycle; chỉ phần tử ghi từ ≥ 1 cycle trước mới được báo `rvalid_o` | `wptr_q`, `clr_i` | CLK-SYS / RST-SYS | `$clog2(Depth)+1` bit |
| `mem_q` | Mảng `Depth × Width`; ghi ở `wptr_q`, đọc ở `rptr_d` vào `rdata_q` | `wdata_i`, `wr_en` | CLK-SYS | `Depth × Width` bit; FPGA: M9K |
| `rdata_q` | Đầu ra bộ nhớ đăng ký, là phần tử tại `rptr_q` | `mem_q`, `rptr_d` | CLK-SYS | `Width` bit, không reset |

## Block diagram

![prim_fifo_sync — vẽ cho đồ án từ rtl/prim_fifo_sync/prim_fifo_sync.sv (nguồn docs/ip/prim_fifo_sync/prim_fifo_sync_block.dgm.yml)](prim_fifo_sync_block.svg){width=90%}

## Giao dịch và luồng dữ liệu

1. **Ghi:** ở cạnh clock có `wvalid_i && wready_o`, `wdata_i` được ghi vào `mem_q[wptr_q]` và `wptr_q` tăng 1.
2. **Hiển thị:** ở cạnh kế tiếp `wptr_vis_q` nhận giá trị mới; từ lúc đó `rvalid_o = 1` (nếu đây là phần tử đầu). Cùng lúc, `rdata_q` đọc lại ô này và có giá trị mới.
3. **Đọc:** ở cạnh clock có `rvalid_o && rready_i`, `rptr_q` tăng 1. Vì `rdata_q` luôn đọc ô tại `rptr_d` (con trỏ đọc kế tiếp), phần tử kế tiếp đã nằm sẵn ở `rdata_o` ở cycle liền sau.

Lý do cần `wptr_vis_q`: khối nhớ M9K đọc "old data" khi đọc và ghi cùng địa chỉ trong cùng một cạnh clock (REF-002 §2.4.1.5). Một phần tử ghi ở cạnh E chưa thể đọc đúng ở cạnh E; nó đọc đúng ở cạnh E+1. Trễ con trỏ ghi 1 cycle làm `rvalid_o` chỉ lên sau khi dữ liệu thật sự có ở `rdata_q`, nên hành vi mô phỏng và phần cứng giống nhau mà không cần mạch bù read-during-write.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `0 ≤ depth_o ≤ Depth` | TEST-F3 (so với mô hình từng cycle) |
| INV-002 | `rvalid_o = 1` ⇒ `rdata_o` bằng phần tử đầu của mô hình | TEST-F3 |
| INV-003 | Phần tử không bao giờ được đọc cùng cạnh clock với lần ghi vào chính ô đó | Kiểm tra mã (`wptr_vis_q`); mutant P3 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-W | valid/ready, `Width` bit (cùng quy ước IHI 0051B) | Sink (nhận dữ liệu) | Vào | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-R | valid/ready, `Width` bit, FWFT | Source (phát dữ liệu) | Ra | CLK-SYS | Bắt buộc | Mọi cấu hình |
| IF-CTL | `clr_i`, `depth_o` | Điều khiển, trạng thái | Vào / ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/prim_fifo_sync/prim_fifo_sync.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp (chỉ các con trỏ) | – | Reset | – | Bất đồng bộ | Mọi |
| `clr_i` | vào | 1 | Xóa đồng bộ | CLK-SYS | Điều khiển | 0 | Cạnh lên | Mọi |
| `wvalid_i` | vào | 1 | Bên ghi có dữ liệu | CLK-SYS | Điều khiển | 0 | Cạnh lên | Mọi |
| `wready_o` | ra | 1 | FIFO chưa đầy | CLK-SYS | Điều khiển | 1 | Tổ hợp từ con trỏ | Mọi |
| `wdata_i` | vào | `Width` | Dữ liệu ghi | CLK-SYS | Dữ liệu | – | Khi ghi | Mọi |
| `rvalid_o` | ra | 1 | Phần tử đầu sẵn sàng | CLK-SYS | Điều khiển | 0 | Tổ hợp từ con trỏ | Mọi |
| `rready_i` | vào | 1 | Bên đọc nhận phần tử | CLK-SYS | Điều khiển | – | Cạnh lên | Mọi |
| `rdata_o` | ra | `Width` | Phần tử đầu | CLK-SYS | Dữ liệu | Không xác định | Thanh ghi; chỉ có nghĩa khi `rvalid_o = 1` | Mọi |
| `depth_o` | ra | `$clog2(Depth)+1` | Số phần tử (0..`Depth`) | CLK-SYS | Trạng thái | 0 | Tổ hợp từ con trỏ | Mọi |

## Hành vi giao thức

- Một lần ghi hoặc đọc là một cạnh clock có valid và ready cùng bằng 1. Bên ghi **NÊN** giữ `wvalid_i` và `wdata_i` ổn định cho tới khi `wready_o = 1`; FIFO không đòi hỏi điều đó vì `wready_o` không phụ thuộc `wvalid_i`.
- `rvalid_o` đã lên thì giữ nguyên cho tới khi phần tử được đọc hoặc `clr_i` (REQ-FUNC-003).
- Ghi khi `wready_o = 0` bị bỏ. Không có cờ lỗi (xem ERR-001).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt; trạng thái đầy/rỗng quan sát qua `wready_o`, `rvalid_o`, `depth_o` | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Bên ghi | **PHẢI** chỉ coi dữ liệu đã vào FIFO khi `wvalid_i && wready_o`. | Đã chốt |
| Độ trễ | Bên dùng **PHẢI** chịu được độ trễ ghi → `rvalid_o` bằng 2 cycle; không được giả định FIFO vừa ghi đã đọc được ngay. | Đã chốt |
| `clr_i` | Bên dùng **NÊN** giữ `wvalid_i = 0` ở cycle `clr_i = 1` nếu cần biết chắc dữ liệu cùng cycle có bị bỏ (FIFO luôn bỏ nó). | Đã chốt |
| ASIC | Bộ nhớ trên ASIC là mảng flip-flop hay macro OpenRAM do bên tích hợp quyết định theo độ sâu. | TBD-001 |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27); Fmax đo được ở PPA-002 | PLL0 của SoC | Một miền duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Chỉ `wptr_q`, `rptr_q`, `wptr_vis_q`; bộ nhớ và `rdata_q` không reset | Đồng bộ với CLK-SYS ở mức hệ thống | Con trỏ = 0 (FIFO rỗng) |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `Width` | Độ rộng một phần tử | 32 | ≥ 1 | bit | – | Độ rộng `wdata_i`, `rdata_o`; số bit nhớ |
| `Depth` | Số phần tử | 16 | Lũy thừa của 2, ≥ 2 (REQ-CFG-001) | phần tử | – | Độ rộng con trỏ và `depth_o`; số khối M9K; Fmax |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `wptr_q`, `rptr_q`, `wptr_vis_q` | `$clog2(Depth)+1` | Không dấu, đếm modulo 2·`Depth` (bit cao là bit vòng) | Địa chỉ bộ nhớ là các bit thấp `$clog2(Depth)` | Quay vòng có chủ đích |
| `depth_o` | `$clog2(Depth)+1` | Không dấu, `wptr_q − rptr_q` modulo 2·`Depth`, dải 0..`Depth` | – | Không tràn vì `wready_o` chặn ghi khi đầy |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM. Trạng thái là cặp con trỏ: rỗng khi `wptr_q = rptr_q`, đầy khi `depth_o = Depth`.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Ghi | `wvalid_i && wready_o` | Ghi `wdata_i` vào `mem_q[wptr_q]`, `wptr_q` + 1 | `depth_o` tăng 1 ở cycle sau | 1 cycle |
| OP-002 Đọc | `rvalid_o && rready_i` | `rptr_q` + 1; `rdata_o` chuyển sang phần tử kế tiếp | `depth_o` giảm 1 ở cycle sau | 1 cycle |
| OP-003 Xóa | `clr_i = 1` | Mọi con trỏ về 0 | FIFO rỗng ở cycle sau | 1 cycle |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 → `rvalid_o` | Ghi vào FIFO rỗng: `rvalid_o` lên sau 2 cycle | `wvalid_i`, `wready_o`, `rvalid_o`, `rdata_o` | TBD-002 (chưa vẽ; độ trễ được kiểm từng cycle bởi TEST-F3) |

## Phân xử, đệm và thông lượng

Không có phân xử. Thông lượng lý thuyết 1 phần tử/cycle ở cả hai phía; độ trễ ghi → đọc 2 cycle. Khi đầy, bên ghi bị chặn bằng `wready_o`; khi rỗng, bên đọc bị chặn bằng `rvalid_o`.

## Bộ nhớ và lưu trữ

| Mã | Loại | Độ sâu × độ rộng | Cổng | Độ trễ đọc | Mask ghi | Reset / khởi tạo | ECC / parity | Hiện thực |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | RAM đơn clock, 1 cổng ghi + 1 cổng đọc | `Depth × Width` | Ghi: `wptr_q`; đọc: `rptr_d` vào `rdata_q` | 1 cycle (đầu ra đăng ký) | Không | Không reset; nội dung chỉ có nghĩa với các phần tử đã ghi | Không | FPGA: M9K (PPA-001); ASIC: TBD-001 |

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
| ERR-001 | `wvalid_i = 1` khi `wready_o = 0` (ghi khi đầy) | Lần ghi bị bỏ; không có cờ lỗi; nội dung không đổi | Không | Bên ghi phải tôn trọng `wready_o` | Không áp dụng |
| ERR-002 | `Depth` không hợp lệ (REQ-CFG-001) | Elaboration dừng với thông báo lỗi | Không | Sửa tham số | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v 0.0.13 → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 100 MHz, virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/prim_summary.csv`, script `fpga/de0-nano/synth_prim/run.sh`.

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Khối nhớ | `Width = 32`, `Depth = 1024`: M9K, ≤ 4 khối | FPGA | Quartus fit (`fit.rpt`, mục M9Ks) | 32 × 1024: **4 M9K** (32 768 bit, đúng 4 khối), 73 LE — đạt (commit `24ee146-dirty`, 2026-12-14). 32 × 256 và 32 × 16: 1 M9K | Cứng (REQ-PPA-001) |
| PPA-002 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | 32 × 1024: 155,57 MHz · 32 × 256: 172,15 MHz · 32 × 16: 215,98 MHz — đạt (≥ 50 MHz) | Cứng |
| PPA-003 | Diện tích logic | Nhỏ so với bộ nhớ | FPGA | Quartus fit | 32 × 1024: 73 LE / 33 FF · 32 × 256: 57 LE / 27 FF · 32 × 16: 34 LE / 15 FF · 256 × 4: 1304 LE / 1289 FF, 0 M9K (bộ nhớ nhỏ bị Quartus giữ ở flip-flop) | Mục tiêu |
| PPA-004 | Diện tích ASIC | TBD | SKY130, OpenLane2 | OpenLane2 | Chưa đo (TBD-001) | – |

Nhận xét: độ sâu rất nhỏ (ví dụ 256 bit × 4 = 1024 bit) không được Quartus đưa vào M9K mà giữ ở flip-flop (xem hàng tương ứng ở PPA-003); đó là hành vi của công cụ khi bộ nhớ nhỏ (REF-002 §2.4.1.4), không phải lỗi của thiết kế.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=prim_fifo_sync` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `prim_fifo_sync` | Toàn bộ FIFO | Top | CLK-SYS / RST-SYS | IF-W, IF-R, IF-CTL |

## Giả định tổng hợp

Không latch; reset bất đồng bộ chỉ cho các con trỏ; mảng nhớ viết theo kiểu đọc trong khối clocked với đầu ra đăng ký (REF-002 §2.4.1.1) để suy ra RAM đồng bộ; không dùng primitive riêng của vendor, không thuộc tính `ramstyle`.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Testbench `dv/prim_fifo_sync/test_prim_fifo_sync.py` so DUT với mô hình hàng đợi **từng cycle** (lấy mẫu ở cạnh xuống): `depth_o`, `wready_o`, `rvalid_o` (kể cả độ trễ đúng 2 cycle) và `rdata_o`. Cấu hình trong `dv/prim_fifo_sync/prim_fifo_sync_tests.yml`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-F1 | REQ-RST-001 | `test_reset_state`: trạng thái sau reset | Rỗng, `wready_o = 1`, `rvalid_o = 0` | Có định hướng | W8D2, W32D16, W32D1024 |
| TEST-F2 | REQ-FUNC-001, 002 | `test_fill_drain_full`: ghi đầy, ghi thêm khi đầy, đọc hết | Đầy đúng `Depth`; ghi thừa bị bỏ; đọc đủ và đúng thứ tự | Biên | W8D2, W32D16, W32D1024 |
| TEST-F3 | REQ-FUNC-001…004, REQ-IF-001 | `test_random_vs_model`: 6 pha × 4000 cycle, xác suất ghi/đọc (0,9/0,2), (0,2/0,9), (0,5/0,5), (1/1), (0,05/0,05), (0,7/0,7), `clr_i` ngẫu nhiên 0,2% | Khớp mô hình từng cycle | Ngẫu nhiên (seed 5) | W8D2, W32D16, W32D1024 |
| TEST-F4 | REQ-FUNC-005 | `test_clear`: xóa khi đầy, xóa cùng cycle với ghi, dùng lại | Rỗng; lần ghi cùng cycle bị bỏ; hoạt động bình thường sau đó | Biên | W8D2, W32D16, W32D1024 |
| TEST-F5 | REQ-PERF-001 | `test_full_rate`: ghi và đọc liên tục 600 cycle | Đẩy 600, đọc ≥ 597; không có cycle trống | Hiệu năng | W32D16, W32D1024 (bỏ qua ở `Depth < 8`) |

## Mô hình tham chiếu và vector chính thức

Mô hình là hàng đợi Python (`collections.deque`) kèm cycle ghi của từng phần tử trong chính testbench. Không có vector chính thức cho FIFO.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA và coverage chức năng (TBD-003); chất lượng test được đo bằng mutation | – |

## Mutation test

Nguồn: `dv/prim_fifo_sync/prim_fifo_sync_mutants.yml`; chạy `make mutate IP=prim_fifo_sync`.

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| P1 | `wready_o` không xét đầy | TEST-F2, F3 |
| P2 | Ngưỡng đầy lệch 1 | TEST-F2, F3 |
| P3 | `rvalid_o` dùng `wptr_q` thay `wptr_vis_q` | TEST-F3 |
| P4 | `rvalid_o` luôn 1 | TEST-F1, F3 |
| P5 | Đọc bộ nhớ bằng `rptr_q` thay `rptr_d` | TEST-F3 |
| P6 | `depth_o` tính ngược | TEST-F3 |
| P7 | Ghi vào địa chỉ của con trỏ đọc | TEST-F3 |
| P8 | `clr_i` không xóa con trỏ ghi | TEST-F4 |
| P9 | `clr_i` không xóa `wptr_vis_q` | TEST-F3, F4 |
| P10 | Đọc cả khi rỗng | TEST-F3 |
| P11 | Con trỏ ghi tăng 2 | TEST-F3 |
| P12 | `clr_i` không ưu tiên hơn đọc | TEST-F3, F4 |

## Kết quả

Chạy ngày 2026-12-14 trên cây làm việc chưa commit dựa trên `24ee146` (các dòng ghi là `24ee146-dirty`, vì `rtl/prim_fifo_sync` chưa được commit). Nguồn: `results/sim/prim_fifo_sync/summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | fifo | Icarus 13.0 | W8D2 / W32D16 / W32D1024 | 5 / 5 / 5 | 0 / 0 / 0 |
| full | fifo | Verilator 5.054 | W8D2 / W32D16 / W32D1024 | 5 / 5 / 5 | 0 / 0 / 0 |
| mutation | fifo | Icarus 13.0 | – | 12/12 mutant bị bắt | 0 lọt |

Lint (`make lint IP=prim_fifo_sync`): sạch ở cả 4 bước. Lưu ý: `test_full_rate` không chạy kiểm tra ở `Depth < 8` (cấu hình W8D2), nên ở đó nó chỉ tính là qua; REQ-PERF-001 được kiểm ở W32D16 và W32D1024. REQ-CFG-001 được kiểm tay bằng Icarus và Verilator (không có dòng trong `results/`).

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | TBD-004: chèn scan ở mức chip (OpenLane2) nếu làm; IP không có cổng DFT riêng |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27); phép đo dùng 10 ns | `derive_clock_uncertainty` | Một nhóm | `fpga/de0-nano/synth_prim/<tên>.sdc` (sinh tự động); `syn/prim_fifo_sync.sdc` riêng: TBD-005 |

## Ngân sách timing giao tiếp

`wready_o`, `rvalid_o` và `depth_o` là tổ hợp từ các con trỏ (một phép trừ và so sánh), không phụ thuộc đầu vào cùng cycle. `rdata_o` là đầu ra thanh ghi. Đường từ `rready_i` tới địa chỉ đọc (`rptr_d` → `mem_q`) là đường tổ hợp qua một bộ cộng; đây là đường quan trọng nhất, bên tích hợp **NÊN** coi `rready_i` là tín hiệu cần đến sớm.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | M9K của Cyclone IV E; đọc đồng bộ, hành vi old-data khi đọc và ghi cùng địa chỉ (REF-002 §2.4.1.5) |
| ASIC (SKY130, OpenLane2) | TBD-001: flip-flop hoặc macro OpenRAM tùy độ sâu |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | IP không phân biệt dữ liệu thường và dữ liệu bí mật; không dùng cho khóa | Không áp dụng |
| Xóa bí mật | `clr_i` chỉ đưa con trỏ về 0; **nội dung bộ nhớ không bị xóa** và có thể đọc lại bằng cách ghi mới rồi đọc | Bên dùng không được đặt dữ liệu bí mật trong FIFO này nếu cần xóa thật (TBD-006) |
| Độ tin cậy dữ liệu | Không có parity/ECC | Không áp dụng |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `mem_q`, con trỏ | TEST-F2, F3; P7, P10, P11 | Mô phỏng, mutation | Mọi | PASS (`24ee146-dirty`) |
| REQ-FUNC-002 | `wready_o`, `wr_en` | TEST-F2, F3; P1, P2 | Mô phỏng, mutation | Mọi | PASS (`24ee146-dirty`) |
| REQ-FUNC-003 | `rvalid_o`, `wptr_vis_q`, `rdata_q` | TEST-F3; P3, P4, P5 | Mô phỏng, mutation | Mọi | PASS (`24ee146-dirty`) |
| REQ-FUNC-004 | `depth_o` | TEST-F3; P6 | Mô phỏng, mutation | Mọi | PASS (`24ee146-dirty`) |
| REQ-FUNC-005 | `always_comb` con trỏ, `wptr_vis_q` | TEST-F4, F3; P8, P9, P12 | Mô phỏng, mutation | Mọi | PASS (`24ee146-dirty`) |
| REQ-IF-001 | `wready_o`, `rvalid_o` | TEST-F3; kiểm tra mã | Mô phỏng, kiểm tra mã | Mọi | PASS (`24ee146-dirty`) |
| REQ-CFG-001 | `g_bad_depth` | Elaboration `Depth = 3`, `1` (tay) | Kiểm tra elaboration | Mọi | Đạt (kiểm tay 2026-12-14, chưa có trong `results/`) |
| REQ-RST-001 | con trỏ | TEST-F1 | Mô phỏng | Mọi | PASS (`24ee146-dirty`) |
| REQ-PERF-001 | toàn khối | TEST-F5 | Mô phỏng | W32D16, W32D1024 | PASS (`24ee146-dirty`) |
| REQ-PPA-001 | `mem_q` | PPA-001 | Tổng hợp Quartus | W32D1024 | Đạt: 4 M9K (`24ee146-dirty`) |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Bên ghi và bên đọc cùng một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | `Depth` là lũy thừa của 2 | Con trỏ quay vòng đơn giản | Kiểm tra lúc elaborate |
| D22 | Quyết định | Đặt tên theo lowRISC | Tên cổng và tham số | Đã chốt |
| D39 | Quyết định | FIFO vào 4 KB cho từng lane của `sha256_cluster` | Lý do tồn tại của IP và của cấu hình `Depth = 1024` | Đã chốt |
| TBD-001 | Chưa quyết | Hiện thực bộ nhớ trên ASIC (flip-flop hay OpenRAM) | PPA ASIC | Cần quyết khi làm ASIC (P2) |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Trước khi tích hợp SoC |
| TBD-004 | Chưa quyết | Chiến lược scan | ASIC | P2 |
| TBD-005 | Chưa quyết | `syn/prim_fifo_sync.sdc` riêng của IP | Timing | Khi làm ASIC |
| TBD-006 | Chưa quyết | Xóa nội dung bộ nhớ khi `clr_i` (nếu dùng cho dữ liệu bí mật) | Bảo mật | Chỉ cần nếu có người dùng như vậy |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| FWFT | First-word-fall-through: phần tử đầu luôn có ở đầu ra, không cần lệnh đọc trước |
| M9K | Khối nhớ 9 Kbit của Cyclone IV E |
| Old data | Khi đọc và ghi cùng địa chỉ trong cùng một cạnh clock, phần đọc trả giá trị cũ |
| Con trỏ vòng | Con trỏ rộng thêm 1 bit để phân biệt FIFO đầy và rỗng |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
3. Quyết định về manifest IP (D24) trong `notes/decisions.md`.
