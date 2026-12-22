---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "prim_arb_rr"
subtitle: "Bộ phân xử round-robin N bên, đầu ra tổ hợp, có khóa quyền và xác nhận"
doc_id: "BLK-ARBRR-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "prim_arb_rr"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/prim_arb_rr/prim_arb_rr.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho primitive prim_arb_rr (D93)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của primitive `prim_arb_rr`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-A*` test của bench `arb` · `A*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`prim_arb_rr` chọn một trong N bên cùng tranh một tài nguyên, theo vòng tròn: bên vừa được dùng quyền ở lần trước có ưu tiên thấp nhất ở lần sau. Đầu ra là tổ hợp từ các yêu cầu hiện tại, nên bên dùng nhận quyền trong cùng cycle. Thứ tự ưu tiên chỉ tiến khi bên dùng xác nhận đã dùng quyền (`ack_i`), và có thể bị khóa cho một burst (`lock_i`).

Hành vi quan sát được:

- Chỉ cấp cho bên đang yêu cầu; `gnt_o` là one-hot hoặc bằng 0; `vld_o = 1` khi có bên được cấp.
- Khi mọi bên cùng yêu cầu liên tục và `ack_i = 1` mỗi cycle, mỗi bên được cấp đúng 1 trong N lần. Một bên yêu cầu liên tục chờ tối đa N − 1 lần cấp.
- Thứ tự ưu tiên chỉ tiến khi `ack_i && vld_o`.
- `lock_i = 1` giữ quyền cho bên thắng gần nhất.

**Bao gồm:** chọn, ghi nhớ bên thắng gần nhất, khóa. **Không bao gồm:** ưu tiên cố định hoặc có trọng số, phân xử nhiều lớp, đăng ký đầu ra (đường req → gnt thuần tổ hợp). Người dùng đầu tiên là `axi_xbar` (AW/AR từng slave, R/B từng master; D93); DMA và `intmap` có thể dùng lại.

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256 (FPGA trước, ASIC sau; D97) |
| Công nghệ / thư viện | FPGA: EP4CE22F17C6 (D7); thuần logic, không bộ nhớ nên không phụ thuộc công nghệ |
| Chế độ hoạt động và tải | Phân xử 1 lần mỗi cycle ở 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | Không có |
| Phụ thuộc bên ngoài | Không |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Chọn một bên đang yêu cầu, one-hot | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Thứ tự round-robin, tiến theo `ack_i` | Bắt buộc | Luôn có | REQ-FUNC-002, 003, 004 |
| FEAT-003 | Khóa quyền cho burst `lock_i` | Bắt buộc | Luôn có | REQ-FUNC-005 |
| FEAT-004 | N tham số hóa, 1…64 | Bắt buộc | Luôn có | REQ-CFG-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Kênh AW và AR của mỗi slave trong `axi_xbar`: nhiều master cùng gửi địa chỉ | Chọn đúng một master mỗi cycle | N = 4 (số master của SoC) | Hai master cùng ghi một slave → hỏng giao dịch | REQ-FUNC-001 | D93 |
| FEAT-002 | Không để Ibex hay DMA bị đói khi tranh chấp một slave | Công bằng, không đói | Chờ ≤ N − 1 lần cấp | Một master bị chặn mãi → treo SoC | REQ-FUNC-002, 003 | D93 |
| FEAT-003 | Kênh R: không xen các beat của hai burst | Giữ quyền tới `rlast` | Burst tới 256 beat | Dữ liệu burst của hai master lẫn nhau | REQ-FUNC-005 | D93 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| Không có | – | Không có chuẩn bên ngoài quy định bộ phân xử; hành vi do D93 quy định | Primitive nội bộ; không trích AXI vì chưa đối chiếu điều khoản cụ thể |

## Nguồn sự thật và xử lý mâu thuẫn

1. Quyết định đã chốt (`notes/decisions.md`, D93) quy định hành vi riêng của sản phẩm.
2. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1) và guide đặt tên/viết mã (D22).
3. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/prim_arb_rr/prim_arb_rr.yml` (D24). Bảng trong tài liệu phải khớp manifest.
4. IP không có thanh ghi.
5. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`; không đoán, không nới lỏng yêu cầu.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| Không có chuẩn bên ngoài áp dụng trực tiếp | – | Primitive nội bộ | – | – |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | `gnt_o` **PHẢI** là one-hot hoặc bằng 0 và **PHẢI** chỉ đặt bit của bên có `req_i = 1`. `vld_o` **PHẢI** bằng 1 khi và chỉ khi `gnt_o ≠ 0`; `idx_o` **PHẢI** là chỉ số của bit được cấp khi `vld_o = 1`. Khi `lock_i = 0`, `vld_o` **PHẢI** bằng 1 nếu có bất kỳ `req_i`. | D93 | Mọi cấu hình | Mô phỏng: TEST-A2, A7; mutant A8 |
| REQ-FUNC-002 | Khi `lock_i = 0`, bên được cấp **PHẢI** là bên đầu tiên có `req_i = 1` khi duyệt vòng tròn bắt đầu từ `last_q + 1`. | D93 | Mọi cấu hình | Mô phỏng: TEST-A3, A7; mutant A3, A7 |
| REQ-FUNC-003 | Một bên yêu cầu liên tục **PHẢI** được cấp sau tối đa N − 1 lần cấp cho bên khác (khi mỗi lần cấp được `ack_i`). Khi mọi bên yêu cầu liên tục và `ack_i = 1` mỗi cycle, thứ tự cấp **PHẢI** là 0, 1, …, N − 1 lặp lại. | D93 | Mọi cấu hình | Mô phỏng: TEST-A3, A6; mutant A1, A3, A7 |
| REQ-FUNC-004 | `last_q` **PHẢI** chỉ cập nhật ở cạnh clock có `ack_i = 1` và `vld_o = 1`, nhận `idx_o`. Không có `ack_i` thì thứ tự ưu tiên không tiến. | D93 | Mọi cấu hình | Mô phỏng: TEST-A4, A7; mutant A1, A2, A9 |
| REQ-FUNC-005 | Khi `lock_i = 1`, chỉ `last_q` **PHẢI** được cấp, và chỉ khi `req_i[last_q] = 1`; nếu bên đó hạ yêu cầu thì `vld_o` **PHẢI** bằng 0 (không chuyển quyền cho bên khác) cho tới khi `lock_i = 0`. | D93 | Mọi cấu hình | Mô phỏng: TEST-A5, A7; mutant A4, A5, A6 |
| REQ-IF-001 | `gnt_o`, `idx_o`, `vld_o` **PHẢI** là hàm tổ hợp của `req_i`, `lock_i` và `last_q`, **PHẢI** không phụ thuộc `ack_i` cùng cycle (tránh vòng tổ hợp với bên dùng tạo `ack_i` từ `valid && ready`). | D93 | Mọi cấu hình | Mô phỏng: TEST-A7; kiểm tra mã |
| REQ-CFG-001 | Khi N nhỏ hơn 1 hoặc lớn hơn 64, elaboration **PHẢI** dừng với thông báo lỗi. | D93 | Mọi cấu hình | Mô phỏng: config `bad_n0`, `bad_n65` (`_expect: elab_fail`); khối `g_bad_n` |
| REQ-RST-001 | Sau `rst_ni` về 0, `last_q` **PHẢI** bằng N − 1, nên lần phân xử đầu tiên bắt đầu từ bên 0. | D22 | Mọi cấu hình | Mô phỏng: TEST-A1; mutant A10 |
| REQ-PPA-001 | Trên FPGA, N = 16 **PHẢI** đạt Fmax ≥ 50 MHz (D27) trên đường thanh ghi → thanh ghi. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-N1 | FEAT-001…004 | – | 1 bên, `idx_o` 1 bit | Suy biến: `gnt_o = req_i` | Mô phỏng Icarus + Verilator |
| CFG-N2, N3, N5, N8 | FEAT-001…004 | – | 2 / 3 / 5 / 8 bên | N lũy thừa 2 và không lũy thừa 2 | Như trên, mutation (N3, N5) |
| CFG-N16 | FEAT-001…004 | – | 16 bên | Biên trên thực tế (`NumSlaves` tối đa 16) | Như trên, tổng hợp |
| CFG-BAD | – | – | N = 0, 65 | Bị từ chối lúc elaborate (REQ-CFG-001) | `_expect: elab_fail` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| Khối chọn (`always_comb`) | Duyệt vòng tròn từ `last_q + 1` tìm bên đầu tiên có `req_i`; hoặc giữ `last_q` khi `lock_i` | `req_i`, `lock_i`, `last_q` → `gnt_o`, `idx_o`, `vld_o` | Tổ hợp | Không |
| `last_q` | Ghi nhớ bên thắng gần nhất, cập nhật khi `ack_i && vld_o` | `idx_o`, `ack_i`, `vld_o` | CLK-SYS / RST-SYS | `$clog2(N)` bit (1 bit khi N = 1) |

## Block diagram

![prim_arb_rr — vẽ cho đồ án từ rtl/prim_arb_rr/prim_arb_rr.sv (nguồn docs/ip/prim_arb_rr/prim_arb_rr_block.dgm.yml)](prim_arb_rr_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. **Phân xử:** trong mỗi cycle, khối chọn tính `gnt_o` từ `req_i`, `lock_i` và `last_q`.
2. **Xác nhận:** bên dùng nhận `gnt_o` và, khi thực sự dùng quyền (ví dụ `valid && ready` của kênh), đặt `ack_i = 1` ở cycle đó.
3. **Cập nhật:** ở cạnh clock có `ack_i && vld_o`, `last_q` nhận `idx_o`; lần phân xử kế tiếp bắt đầu từ bên sau đó.
4. **Burst:** bên dùng đặt `lock_i = 1` từ cycle sau lần `ack_i` đầu tiên của burst tới hết cycle `ack_i` của beat cuối. Trong thời gian đó chỉ bên thắng được cấp.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `gnt_o` có tối đa một bit bằng 1, và chỉ ở vị trí có `req_i` | TEST-A7 (so với mô hình từng cycle) |
| INV-002 | `vld_o = |gnt_o` | TEST-A7 |
| INV-003 | `last_q < N` | Kiểm tra mã (phép `% N`); TEST-A7 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-ARB | `req_i`/`lock_i`/`ack_i` vào; `gnt_o`/`idx_o`/`vld_o` ra | Phân xử | Vào / ra | CLK-SYS | Bắt buộc | Mọi cấu hình |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/prim_arb_rr/prim_arb_rr.sv`. `IdxW = (N > 1) ? $clog2(N) : 1`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ, tích cực mức thấp (chỉ `last_q`) | – | Reset | – | Bất đồng bộ | Mọi |
| `req_i` | vào | N | Yêu cầu của từng bên | CLK-SYS | Điều khiển | 0 | Tổ hợp tới `gnt_o` | Mọi |
| `lock_i` | vào | 1 | Giữ quyền cho `last_q` | CLK-SYS | Điều khiển | 0 | Tổ hợp tới `gnt_o` | Mọi |
| `ack_i` | vào | 1 | Quyền cấp đã được dùng | CLK-SYS | Điều khiển | 0 | Cạnh lên (cập nhật `last_q`) | Mọi |
| `gnt_o` | ra | N | Bên được cấp (one-hot hoặc 0) | CLK-SYS | Điều khiển | 0 | Tổ hợp | Mọi |
| `idx_o` | ra | `IdxW` | Chỉ số bên được cấp | CLK-SYS | Dữ liệu | 0 | Tổ hợp; có nghĩa khi `vld_o = 1` | Mọi |
| `vld_o` | ra | 1 | Có bên được cấp | CLK-SYS | Điều khiển | 0 | Tổ hợp | Mọi |

## Hành vi giao thức

- Đầu ra thay đổi theo `req_i` trong cùng cycle; bên dùng **PHẢI** lấy mẫu `gnt_o` ở cạnh clock cùng cycle đã tính ra nó.
- `ack_i` chỉ có tác dụng khi `vld_o = 1`.
- Khi `lock_i = 1` mà bên giữ quyền hạ `req_i`, không ai được cấp (REQ-FUNC-005); bên dùng chịu trách nhiệm hạ `lock_i`.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| Không áp dụng: IP không phát ngắt | | | | | | |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| `ack_i` | Bên dùng **PHẢI** đặt `ack_i` chỉ khi quyền cấp ở cycle đó thực sự được dùng; không được tạo `ack_i` từ `gnt_o` qua đường tổ hợp phụ thuộc `vld_o` ngược lại (tránh vòng). | Đã chốt |
| `lock_i` | Bên dùng **PHẢI** đặt `lock_i = 1` từ cycle sau lần `ack_i` đầu của burst tới hết cycle `ack_i` của beat cuối; hạ `lock_i` ngay sau beat cuối. Nếu hạ sớm, bên khác có thể chen vào giữa burst. | Đã chốt |
| Timing | Đường `req_i` → `gnt_o` là tổ hợp có độ sâu O(N); bên tích hợp **NÊN** dùng N nhỏ trên đường găng. | Đã chốt |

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
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | `last_q` | Đồng bộ với CLK-SYS ở mức hệ thống | `last_q = N − 1` |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `N` | Số bên yêu cầu | 4 | 1…64 (REQ-CFG-001) | bên | – | Độ rộng `req_i`, `gnt_o`, `idx_o`; độ sâu logic chọn |
| `IdxW` (localparam) | Độ rộng chỉ số | `(N > 1) ? $clog2(N) : 1` | – | bit | `N` | Độ rộng `idx_o`, `last_q` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `last_q`, `idx_o` | `IdxW` | Không dấu, 0…N − 1 | Chỉ số tính bằng số nguyên 32 bit rồi `% N`, cắt về `IdxW` | Quay vòng bằng phép `% N` |
| `gnt_o`, `req_i` | N | Một bit mỗi bên | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM. Trạng thái duy nhất là `last_q`.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Phân xử | Bất kỳ `req_i`, `lock_i = 0` | Duyệt vòng tròn từ `last_q + 1` | `gnt_o`, `idx_o`, `vld_o` | Tổ hợp (0 cycle) |
| OP-002 Giữ quyền | `lock_i = 1` | Chỉ `last_q`, chỉ khi `req_i[last_q]` | `gnt_o` một bit hoặc 0 | Tổ hợp |
| OP-003 Xác nhận | `ack_i && vld_o` | `last_q <= idx_o` | Ưu tiên tiến ở cạnh clock kế | 1 cycle |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001, OP-003 | N = 4, mọi bên yêu cầu liên tục: cấp 0, 1, 2, 3, 0, … | `req_i`, `ack_i`, `gnt_o`, `idx_o` | TBD-002 (chưa vẽ; thứ tự được kiểm bởi TEST-A3) |

## Phân xử, đệm và thông lượng

Một lần phân xử mỗi cycle, không có độ trễ. Không có đệm. Round-robin công bằng cấp theo thứ tự vòng tròn cho các bên đang yêu cầu; bên không yêu cầu bị bỏ qua mà không tốn cycle.

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài thanh ghi `last_q`.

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
| ERR-001 | N ngoài 1…64 (REQ-CFG-001) | Elaboration dừng với thông báo `N must be in 1..64` | Không | Sửa tham số | Không áp dụng |
| ERR-002 | `lock_i = 1` mà bên giữ quyền hạ `req_i` | `vld_o = 0`; không có cờ lỗi; bên dùng phải hạ `lock_i` | Không | Bên dùng hạ `lock_i` | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 100 MHz, virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/prim_summary.csv`, script `fpga/de0-nano/synth_prim/run.sh` (cấu hình `arb_n4`, `arb_n8`, `arb_n16`).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax (đường thanh ghi → thanh ghi qua `last_q`) | ≥ 50 MHz (D27), N = 16 | FPGA, Slow 85C | Quartus STA | N = 4: 234,58 MHz · N = 8: 134,86 MHz · N = 16: **108,68 MHz** — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit | N = 4: 37 LE / 2 FF · N = 8: 124 LE / 3 FF · N = 16: 406 LE / 4 FF; 0 M9K. Diện tích tăng nhanh hơn tuyến tính theo N vì phép `% N` với `last_q` biến đổi | Mục tiêu |

Ghi chú: Fmax ở đây chỉ phản ánh đường có thanh ghi. Đường tổ hợp `req_i` → `gnt_o` do bên tích hợp ràng buộc trong thiết kế chứa nó (xem mục Ngân sách timing giao tiếp). Điều kiện: commit và phiên bản tool ở `results/syn_fpga/prim_summary.csv`.

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=prim_arb_rr` sạch: Verilator `-Wall`, Icarus elaborate, Verible (luật lowRISC), định dạng.

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `prim_arb_rr` | Toàn bộ bộ phân xử | Top | CLK-SYS / RST-SYS | IF-ARB |

## Giả định tổng hợp

Không latch; reset bất đồng bộ chỉ cho `last_q`; vòng `for` có cận cố định N nên được trải ra lúc tổng hợp.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Testbench `dv/prim_arb_rr/test_prim_arb_rr.py` so DUT với mô hình Python **từng cycle**: lái đầu vào ở cạnh xuống, đợi 1 ns cho tổ hợp ổn định, so `gnt_o`, `idx_o`, `vld_o`; mô hình cập nhật `last` theo `ack && vld`. Cấu hình trong `dv/prim_arb_rr/prim_arb_rr_tests.yml`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-A1 | REQ-RST-001 | `test_reset_state`: không yêu cầu; rồi mọi bên yêu cầu | Không cấp; lần đầu cấp bên 0 | Có định hướng | N1…N16 |
| TEST-A2 | REQ-FUNC-001 | `test_single_requester`: mỗi bên yêu cầu một mình, có và không `ack_i` | Bên đó được cấp, `gnt_o` one-hot | Có định hướng | N1…N16 |
| TEST-A3 | REQ-FUNC-002, 003 | `test_fair_all_request`: mọi bên yêu cầu, `ack_i` mỗi cycle, 6 vòng | Thứ tự 0…N − 1 lặp; mỗi bên đúng 6 lần | Công bằng | N1…N16 |
| TEST-A4 | REQ-FUNC-004 | `test_no_ack_no_advance`: không `ack_i` 5 cycle | Cùng kết quả nhiều cycle | Có định hướng | N1…N16 |
| TEST-A5 | REQ-FUNC-005 | `test_lock`: khóa 4 cycle khi mọi bên yêu cầu; owner hạ `req_i`; hết khóa | Giữ owner; rồi `vld_o = 0`; rồi bên kế tiếp sau owner | Có định hướng | N1…N16 |
| TEST-A6 | REQ-FUNC-003 | `test_no_starvation`: bên 0 yêu cầu liên tục giữa tải ngẫu nhiên 3000 cycle | Không bị bỏ qua quá N − 1 lần liên tiếp | Ngẫu nhiên (seed 7) | N1…N16 |
| TEST-A7 | REQ-FUNC-001…005, REQ-IF-001 | `test_random_vs_model`: 5 chế độ tải × 3000 cycle, `req_i`/`lock_i`/`ack_i` ngẫu nhiên | Khớp mô hình từng cycle | Ngẫu nhiên (seed 5) | N1…N16 |

## Mô hình tham chiếu và vector chính thức

Mô hình là hàm Python trong testbench (duyệt vòng tròn từ `last + 1`). Không có vector chính thức cho bộ phân xử.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA và coverage chức năng (TBD-003); chất lượng test được đo bằng mutation | – |

## Mutation test

Nguồn: `dv/prim_arb_rr/prim_arb_rr_mutants.yml`; chạy `make mutate IP=prim_arb_rr` (cấu hình N3, N5).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| A1 | `last_q` không cập nhật | TEST-A3, A6, A7 |
| A2 | `last_q` cập nhật không cần `ack_i` | TEST-A4, A7 |
| A3 | Ưu tiên bắt đầu từ `last_q` thay vì `last_q + 1` | TEST-A3, A6, A7 |
| A4 | Bỏ qua `lock_i` | TEST-A5, A7 |
| A5 | Khóa vẫn cấp khi owner đã hạ `req_i` | TEST-A5, A7 |
| A6 | Khóa nhả sang bên khác khi owner hạ `req_i` | TEST-A5, A7 |
| A7 | Ưu tiên cố định (luôn từ bên 0) | TEST-A3, A6, A7 |
| A8 | `idx_o` lệch một so với `gnt_o` | TEST-A2, A3, A7 |
| A9 | `last_q` cập nhật cả khi không có bên thắng | TEST-A7 |
| A10 | Giá trị reset `last_q` là 0 | TEST-A1, A7 |

## Kết quả

Nguồn: `results/sim/prim_arb_rr/summary.csv`. Số liệu ghi lại sau khi chạy suite `full` và `make mutate`; bảng dưới được cập nhật từ file đó.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | arb | Icarus 13.0 | N1, N2, N3, N5, N8, N16 (7 test); `bad_n0`, `bad_n65` (1) | 7 × 6 + 2 | 0 |
| full | arb | Verilator 5.054 | như trên | 7 × 6 + 2 | 0 |
| mutation | arb | Icarus 13.0 | N3, N5 | 10/10 mutant bị bắt | 0 lọt |

Lint (`make lint IP=prim_arb_rr`): sạch ở cả 4 bước.

# DFT và khả năng kiểm tra

| Chủ đề | Yêu cầu / quyết định |
|---|---|
| Scan | Hoãn cùng ASIC (D97); IP không có cổng DFT riêng |
| Clock / reset khi test | `rst_ni` phải điều khiển được trực tiếp ở chế độ test |

# Tích hợp physical design và timing

## Ràng buộc timing

| Mã clock | Cổng / nguồn | Chính / sinh ra | Chu kỳ / dạng sóng | Độ trễ / uncertainty | Nhóm clock / chế độ | Nguồn ràng buộc |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Chính | 20 ns (50 MHz, D27); phép đo dùng 10 ns | `derive_clock_uncertainty` | Một nhóm | `fpga/de0-nano/synth_prim/<tên>.sdc` (sinh tự động) |

## Ngân sách timing giao tiếp

`gnt_o`, `idx_o`, `vld_o` là tổ hợp từ `req_i`, `lock_i` và `last_q`. Đường vào → ra của khối là tổ hợp thuần; bên tích hợp **PHẢI** tính đường này vào ngân sách của đường găng (ví dụ `req_i` từ `awvalid` của master tới `awready` của slave trong `axi_xbar`). Đường `idx_o` → `last_q` là đường thanh ghi.

## Danh mục timing exception

| Mã | Loại / lệnh SDC | Từ | Qua | Tới | Giá trị | Chế độ | Lý do kỹ thuật |
|---|---|---|---|---|---|---|---|
| Không có | | | | | | | |

## Giả định vật lý

| Chủ đề | Yêu cầu / giả định |
|---|---|
| FPGA | Thuần logic LUT; không phụ thuộc khối đặc biệt |
| ASIC | Hoãn (D97); thuần logic tổ hợp, không có yêu cầu riêng |

# Bảo mật, an toàn và độ tin cậy

| Chủ đề | Yêu cầu / lý do | Kiểm chứng / hành vi mong đợi |
|---|---|---|
| Ranh giới bảo mật, mô hình đe dọa | IP không phân biệt các bên; không có đặc quyền | Không áp dụng |
| Độ tin cậy | Công bằng round-robin ngăn một master làm đói master khác (không phải biện pháp chống tấn công từ chối dịch vụ) | REQ-FUNC-003 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `always_comb` | TEST-A2, A7; A8 | Mô phỏng, mutation | Mọi | PASS |
| REQ-FUNC-002 | `always_comb` (nhánh `lock_i = 0`) | TEST-A3, A7; A3, A7 | Mô phỏng, mutation | Mọi | PASS |
| REQ-FUNC-003 | `always_comb`, `last_q` | TEST-A3, A6; A1, A3, A7 | Mô phỏng, mutation | Mọi | PASS |
| REQ-FUNC-004 | `always_ff` | TEST-A4, A7; A1, A2, A9 | Mô phỏng, mutation | Mọi | PASS |
| REQ-FUNC-005 | `always_comb` (nhánh `lock_i = 1`) | TEST-A5, A7; A4, A5, A6 | Mô phỏng, mutation | Mọi | PASS |
| REQ-IF-001 | `always_comb` | TEST-A7; kiểm tra mã | Mô phỏng, kiểm tra mã | Mọi | PASS |
| REQ-CFG-001 | `g_bad_n` | `bad_n0`, `bad_n65` | Elaboration | Mọi | PASS |
| REQ-RST-001 | `always_ff` | TEST-A1; A10 | Mô phỏng, mutation | Mọi | PASS |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | N16 | Đạt: 108,68 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Mọi bên cùng một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Bên dùng tuân thủ hợp đồng `ack_i`/`lock_i` ở mục Hợp đồng tích hợp | Công bằng và không xen burst | Đã chốt |
| D22 | Quyết định | Đặt tên theo lowRISC | Tên cổng và tham số | Đã chốt |
| D93 | Quyết định | Crossbar dùng round-robin, R khóa tới `rlast` | Lý do tồn tại của IP và của `lock_i` | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC trong tài liệu này | Đã chốt |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Cùng formal của `axi_xbar` |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Round-robin | Phân xử vòng tròn: bên vừa được cấp có ưu tiên thấp nhất ở lần sau |
| One-hot | Vectơ có đúng một bit bằng 1 |
| Khóa (lock) | Giữ quyền cho một bên suốt một burst |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide (`docs/references/style_guides/lowrisc/`, commit `854db0b`).
3. Quyết định về manifest IP (D24) và D93 trong `notes/decisions.md`.
