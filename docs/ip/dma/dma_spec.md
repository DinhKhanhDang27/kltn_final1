---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "dma"
subtitle: "DMA một kênh MEM2STREAM đẩy bộ nhớ vào cụm SHA-256"
doc_id: "BLK-DMA-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "dma"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/dma/dma.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho DMA tối giản (D94, D95)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `dma`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-DM*` test của bench `dma` · `D*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`dma` đọc một message trong bộ nhớ (SRAM hoặc SDRAM, qua crossbar) và đẩy nó ra AXI4-Stream vào `sha256_cluster` (đường B của SoC). Firmware chỉ cần ghi địa chỉ nguồn, độ dài, `tuser` rồi `START`. Đây là bản tối giản cho lần chạy board đầu (D94): một kênh, chỉ `MEM2STREAM`, không scatter-gather, không descriptor.

Hành vi quan sát được:

- Đọc bằng burst INCR, mỗi burst tối đa `DmaMaxBurst` beat, không vượt biên 4 KB, một burst outstanding.
- Mỗi word bị đảo byte (bộ nhớ little-endian, cụm SHA-256 nhận byte đầu ở `tdata[31:24]`); `tkeep` dồn trái ở beat cuối; `tlast` ở beat cuối của message; `tuser` giữ suốt message.
- `RRESP` lỗi: vẫn đẩy đủ số beat để giữ khung message, đặt `STATUS.err`.
- Ngắt mức khi xong (`INTR_STATE.done` và `INTR_ENABLE.done`).

**Bao gồm:** cổng thanh ghi AXI (qua `axi_apb_bridge` và `dma_reg_top` do reggen sinh), lõi đọc, đảo byte, AXIS. **Không bao gồm:** scatter-gather, `MEM2MEM`, `STREAM2MEM`, nhiều kênh, burst ghi, địa chỉ nguồn không căn 4 byte (hai bit thấp bị bỏ qua), timeout đọc, ngắt lỗi riêng (TBD-001, TBD-002).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7); thuần logic và thanh ghi |
| Chế độ hoạt động và tải | Chuyển message 4 KB–vài MB; 50 MHz (D27) |
| Bối cảnh bảo mật / đặc quyền | Không kiểm quyền; DMA đọc được mọi vùng mà crossbar cho phép |
| Phụ thuộc bên ngoài | `axi_apb_bridge` (BLK-AXIAPB-001), `apb_pkg`, `reggen` |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Đọc `LEN` byte từ `SRC_ADDR`, đẩy AXIS | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Đảo byte, `tkeep` dồn trái, `tlast`, `tuser` | Bắt buộc | Luôn có | REQ-FUNC-002, 003 |
| FEAT-003 | Chia burst theo `DmaMaxBurst` và biên 4 KB | Bắt buộc | Luôn có | REQ-FUNC-004 |
| FEAT-004 | Xử lý `RRESP` lỗi và `LEN = 0` | Bắt buộc | Luôn có | REQ-FUNC-005, 006 |
| FEAT-005 | Trạng thái, `BYTES_DONE`, ngắt | Bắt buộc | Luôn có | REQ-FUNC-007, 008 |
| FEAT-006 | Backpressure AXIS và bộ nhớ chậm | Bắt buộc | Luôn có | REQ-IF-001 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Băm file đọc từ thẻ SD hoặc video đã lưu trong SDRAM mà không tốn CPU | Chuyển 4 KB–MB nhanh | 1 word/cycle tối đa | CPU bận, băm chậm | REQ-FUNC-001 | D37, D94 |
| FEAT-002 | Cụm SHA-256 nhận byte đầu ở `tdata[31:24]` | Đảo byte đúng; `tkeep`/`tlast` đúng | Mọi message | Digest sai | REQ-FUNC-002, 003 | D94, SPEC BLK-SHA256CL-001 |
| FEAT-003 | DMA dùng chung bus với Ibex | Burst vừa phải, không vượt 4 KB (AXI) | ≤ 16 beat | Vi phạm AXI hoặc làm Ibex đói | REQ-FUNC-004 | D93, D94 |
| FEAT-004 | Lỗi đọc bộ nhớ | Giữ khung message để cluster không kẹt | Đủ beat | Cluster chờ mãi beat cuối | REQ-FUNC-005 | D94 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0022 Issue H.c (AMBA AXI4); `docs/references/specs/IHI0022Hc_amba_axi_ace_protocol_spec.pdf` | Burst INCR không vượt biên 4 KB; quy tắc bắt tay | Điều khoản cụ thể chưa đối chiếu từng mục (TBD-003) |
| REF-002 | ARM IHI 0051 Issue B (AXI4-Stream); `docs/references/specs/IHI0051B_amba_axi_stream_protocol_spec.pdf` | `TVALID` giữ tới `TREADY`; `TKEEP`, `TLAST`, `TUSER` | DMA là nguồn, cluster là sink |
| REF-003 | `docs/ip/sha256_cluster/sha256_cluster_spec.md` (BLK-SHA256CL-001) | Quy ước `tkeep` dồn trái, `tuser` 53 bit (mục 9.1 SPEC SoC) | Hợp đồng phía sink |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn giao thức bên ngoài (REF-001, REF-002) quy định hành vi giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D55, D94, D95) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/dma/dma.yml` (D24); thanh ghi: `rtl/dma/dma_regs.yml` (D25).
5. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA AXI4 | Subset | Master (chỉ kênh đọc), slave (thanh ghi, giao dịch đơn) | Không dùng AW/W/B của master | Master chỉ phát INCR `arsize = 2`; `arid = 0` |
| AMBA AXI4-Stream | IHI 0051B | Nguồn | `TKEEP`, `TLAST`, `TUSER` | Không có `TSTRB`, `TID`, `TDEST` |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | Sau `CTRL.start` với `LEN > 0`, DMA **PHẢI** đọc đúng `ceil(LEN / 4)` word liên tiếp bắt đầu từ `SRC_ADDR` (căn xuống 4 byte) và đẩy đúng từng word ra AXIS theo thứ tự. | D94 | Mọi cấu hình | Mô phỏng: TEST-DM1, DM2, DM3, DM4; mutant D4, D10 |
| REQ-FUNC-002 | Mỗi word **PHẢI** được đảo byte: `tdata = {b0, b1, b2, b3}` với `b0` là byte ở địa chỉ thấp nhất. | D94 | Mọi cấu hình | Mô phỏng: TEST-DM1…DM4; mutant D1 |
| REQ-FUNC-003 | `tlast` **PHẢI** bằng 1 ở beat cuối của message và chỉ ở đó; `tkeep` **PHẢI** là `1111` ở mọi beat trừ beat cuối, và ở beat cuối dồn trái theo `LEN mod 4` (`1000`, `1100`, `1110`, hoặc `1111`); `tuser` **PHẢI** bằng `{TUSER_HI, TUSER_LO}` đã chốt lúc `START` ở mọi beat. | D94 | Mọi cấu hình | Mô phỏng: TEST-DM1, DM2; mutant D2, D3, D5, D15 |
| REQ-FUNC-004 | Mỗi burst đọc **PHẢI** có `arlen + 1 ≤ DmaMaxBurst`, không vượt biên 4 KB, `araddr` căn 4 byte và liên tục với burst trước; tổng beat **PHẢI** bằng `ceil(LEN / 4)`. | REF-001, D94 | Mọi cấu hình | Mô phỏng: monitor AR, TEST-DM3; mutant D6, D7, D8 |
| REQ-FUNC-005 | Khi một beat đọc có `RRESP ≠ OKAY`, DMA **PHẢI** vẫn đẩy đủ số beat của message và **PHẢI** đặt `STATUS.err`; `STATUS.done` **PHẢI** lên khi hết message. | D94 | Mọi cấu hình | Mô phỏng: TEST-DM5; mutant D9 |
| REQ-FUNC-006 | Với `LEN = 0`, DMA **PHẢI** không phát AR hay AXIS, đặt `STATUS.err` và `STATUS.done`, không phát ngắt. `CTRL.start` khi đang bận **PHẢI** bị bỏ qua; thanh ghi đổi khi bận **PHẢI** không ảnh hưởng lần chuyển đang chạy. | D94 | Mọi cấu hình | Mô phỏng: TEST-DM6, DM7; mutant D13 |
| REQ-FUNC-007 | `STATUS.busy` **PHẢI** bằng 1 từ sau `START` tới khi chuyển xong; `STATUS.done` và `STATUS.err` **PHẢI** được xóa khi `START`; `BYTES_DONE` **PHẢI** bằng số byte đã đẩy (đúng `LEN` khi xong, đếm beat cuối theo `tkeep`). | D94 | Mọi cấu hình | Mô phỏng: TEST-DM1, DM2, DM7; mutant D11 |
| REQ-FUNC-008 | `irq_o` **PHẢI** bằng `INTR_STATE.done & INTR_ENABLE.done`; `INTR_STATE.done` **PHẢI** được đặt khi một lần chuyển (`LEN > 0`) kết thúc và xóa bằng cách ghi 1 (w1c). | D55, D94 | Mọi cấu hình | Mô phỏng: TEST-DM7; mutant D16 |
| REQ-IF-001 | AXIS **PHẢI** theo IHI 0051B: `tvalid` giữ tới `tready`, payload ổn định; `rready` của master đọc **PHẢI** chỉ lên khi `tready = 1`; DMA **PHẢI** chịu được `tready` thấp và bộ nhớ chậm bất kỳ mà không mất hay lặp beat. | REF-002 | Mọi cấu hình | Mô phỏng: TEST-DM4, bộ nhận AXIS có kiểm ổn định; mutant D12, D14 |
| REQ-IF-002 | Cổng thanh ghi **PHẢI** trả `SLVERR` cho ghi với `strb ≠ 1111`, địa chỉ không có thanh ghi, và burst (theo `axi_apb_bridge`). | D95 | Mọi cấu hình | Mô phỏng: TEST-DM8 |
| REQ-CFG-001 | Khi `DmaMaxBurst` ngoài 1…16, elaboration **PHẢI** dừng với thông báo lỗi. | D94 | Mọi cấu hình | Mô phỏng: config `bad_burst0`, `bad_burst17` |
| REQ-RST-001 | Khi `rst_ni` về 0, DMA **PHẢI** về rảnh, thanh ghi về 0, không còn AXIS hay AR; dùng lại được ngay sau khi nhả reset. | D22 | Mọi cấu hình | Mô phỏng: TEST-DM9 |
| REQ-PPA-001 | Trên FPGA DMA **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-B16 | FEAT-001…006 | – | `DmaMaxBurst = 16`, ID 4 | Mặc định SoC (crossbar `BurstEn = 1`) | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-B1 | FEAT-001…006 | – | `DmaMaxBurst = 1` | Crossbar `BurstEn = 0` | Mô phỏng |
| CFG-B5 | FEAT-001…006 | – | `DmaMaxBurst = 5`, ID 2 | Không lũy thừa 2 | Mô phỏng, mutation |
| CFG-BAD | – | – | `DmaMaxBurst` = 0, 17 | Bị từ chối lúc elaborate | `_expect: elab_fail` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `axi_apb_bridge` | Cổng thanh ghi AXI → APB | AXI slave, APB | CLK-SYS / RST-SYS | Xem BLK-AXIAPB-001 |
| `dma_reg_top` | Khối thanh ghi APB do reggen sinh | APB, `reg2hw`, `hw2reg` | CLK-SYS / RST-SYS | Thanh ghi |
| `dma_engine` | Chia burst, phát AR, nhận R, đảo byte, AXIS | `reg2hw`, AXI master (AR, R), AXIS | CLK-SYS / RST-SYS | `state_q`, `addr_q`, `beats_left_q`, `last_bytes_q`, `tuser_q`, `len_q`, `err_q`, `done_q`, `bytes_q` |
| `dma` | Ghép các khối; `irq_o` | Toàn bộ cổng | CLK-SYS / RST-SYS | – |

## Block diagram

![dma — vẽ cho đồ án từ rtl/dma/dma.sv (nguồn docs/ip/dma/dma_block.dgm.yml)](dma_block.svg){width=100%}

## Giao dịch và luồng dữ liệu

1. Firmware ghi `SRC_ADDR`, `LEN`, `TUSER_LO`, `TUSER_HI`, rồi `CTRL.start`.
2. `StIdle` → (chốt `tuser`, `addr_q`, số beat, `len_q` của burst đầu) → `StAr`: phát AR (`arsize = 2`, INCR, `arlen = len_q`).
3. `StData`: mỗi beat R có `tready` được đẩy ra AXIS (R đi thẳng ra AXIS, `rready = tready`). Sau `rlast` của burst: còn beat thì tính burst kế và quay lại `StAr`; hết thì `StIdle`, `STATUS.done = 1`, xung `done_pulse_o` đặt `INTR_STATE.done`.
4. Độ dài burst = `min(DmaMaxBurst, số beat tới biên 4 KB, số beat còn lại)`.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | Mọi `araddr` căn 4 byte, burst không vượt biên 4 KB, `arlen + 1 ≤ DmaMaxBurst` | Monitor AR (DV); mutant D6, D7 |
| INV-002 | Tại một thời điểm chỉ một burst outstanding | Kiểm tra mã (FSM `StAr` → `StData`) |
| INV-003 | `tlast = 1` đúng một lần mỗi message | TEST-DM1…DM4 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-REG | AXI4 slave, giao dịch đơn, 32 bit | Slave (S4, `0x5001_0000`) | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-MEM | AXI4 master, chỉ AR/R, 32 bit | Master (M2) | Ra/vào | CLK-SYS | Bắt buộc | Mọi |
| IF-MSG | AXI4-Stream 32 bit, `tkeep`, `tlast`, `tuser` 53 bit | Nguồn | Ra | CLK-SYS | Bắt buộc | Mọi |
| IF-IRQ | Mức | Nguồn (intmap 6) | Ra | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/dma/dma.sv`. Cổng thanh ghi `s_*`: AXI4 slave như `axi_apb_bridge` (BLK-AXIAPB-001), ID `IdWidth`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i`, `rst_ni` | vào | 1 | Clock; reset bất đồng bộ mức thấp | – | Clock/Reset | – | – | Mọi |
| `s_*` | vào/ra | AXI4, ID `IdWidth` | Cổng thanh ghi | CLK-SYS | Giao thức | `ready`/`valid` = 0 | Cạnh lên | Mọi |
| `m_arvalid_o`, `m_arready_i`, `m_araddr_o`, `m_arlen_o` | ra/vào | 1, 1, 32, 8 | Kênh AR của master đọc | CLK-SYS | Giao thức | 0 | Cạnh lên | Mọi |
| `m_rvalid_i`, `m_rready_o`, `m_rdata_i`, `m_rresp_i`, `m_rlast_i` | vào/ra | 1, 1, 32, 2, 1 | Kênh R | CLK-SYS | Giao thức | `m_rready_o` = 0 | Cạnh lên | Mọi |
| `msg_tvalid_o`, `msg_tready_i`, `msg_tdata_o`, `msg_tkeep_o`, `msg_tlast_o`, `msg_tuser_o` | ra/vào | 1, 1, 32, 4, 1, 53 | AXIS tới cluster | CLK-SYS | Giao thức | `tvalid` = 0 | Cạnh lên | Mọi |
| `irq_o` | ra | 1 | Ngắt mức | CLK-SYS | Ngắt | 0 | Từ thanh ghi | Mọi |

ID, `arsize`, `arburst`, `arlock`, `arcache`, `arprot` của master đọc không có cổng: crossbar/top đặt `arid = 0`, `arsize = 2`, INCR, các trường còn lại 0. Các kênh AW, W, B của master không có (DMA không ghi bộ nhớ); `top_*` nối `awvalid`, `wvalid`, `bready` của M2 về 0.

## Hành vi giao thức

- AR: `m_arvalid_o` chỉ ở `StAr`, `araddr`, `arlen` từ thanh ghi (ổn định tới `arready`).
- R/AXIS: `msg_tvalid_o = StData && rvalid`; `m_rready_o = StData && tready`. Beat R được nhận cùng lúc với beat AXIS; payload AXIS lấy trực tiếp từ R nên ổn định khi bộ nhớ giữ R (quy tắc AXI).
- Địa chỉ AR mới chỉ phát sau khi `rlast` của burst trước đã được nhận (một burst outstanding).

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_o` | Mức cao | `INTR_STATE.done & INTR_ENABLE.done` | Ghi 1 vào `INTR_STATE.done` hoặc tắt `INTR_ENABLE.done` | `INTR_ENABLE` | Không (cùng clock) | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Cluster | `sha256_cluster` **PHẢI** nhận `tuser` ở beat đầu, `tkeep` dồn trái và `tlast` như mô tả (REF-003). | Đã chốt |
| Crossbar | DMA nối ở M2; `top_*` **PHẢI** nối AW/W/B của M2 về hằng. Khi crossbar có `BurstEn = 0` thì `DmaMaxBurst` **PHẢI** bằng 1 (nếu không burst bị `SLVERR` và `STATUS.err` lên). | Đã chốt |
| Firmware | Firmware **PHẢI** ghi thanh ghi bằng truy cập 32 bit; **NÊN** chờ `STATUS.done` hoặc ngắt trước khi đổi thanh ghi. Message dài hơn 4 GB không hỗ trợ. | Đã chốt |
| Reset | Cùng reset với crossbar và cluster. | Đã chốt |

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
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | Mọi thanh ghi và FSM | Đồng bộ với CLK-SYS ở mức hệ thống | Rảnh, mọi thanh ghi 0 |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `DmaMaxBurst` | Số beat tối đa mỗi burst đọc | 16 | 1…16 (REQ-CFG-001) | beat | `XbarBurstEn` | Độ dài burst, thông lượng, độ trễ của Ibex |
| `IdWidth` | Độ rộng ID cổng thanh ghi | 4 | ≥ 1 | bit | – | Độ rộng ID `s_*` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `SRC_ADDR` | 32 | Địa chỉ byte; hai bit thấp bị bỏ | – | Cộng địa chỉ quay vòng 32 bit (không kiểm) |
| `LEN` | 32 | Byte, 1…2^32 − 1 | Số beat = `ceil(LEN / 4)` | – |
| `tuser` | 53 | `{TUSER_HI[20:0], TUSER_LO[31:0]}` | – | – |
| `BYTES_DONE` | 32 | Byte | – | – |
| Thứ tự byte | 32 | `tdata = {b0, b1, b2, b3}`, `b0` = byte ở địa chỉ thấp nhất | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

| Trạng thái | Ý nghĩa | Chuyển tiếp |
|---|---|---|
| `StIdle` | Rảnh | `start` và `LEN > 0` → `StAr`; `start` và `LEN = 0` → ở lại, đặt `done`, `err` |
| `StAr` | Phát AR | `arready` → `StData` |
| `StData` | Nhận R, đẩy AXIS | `rlast` và còn beat → `StAr`; `rlast` và hết beat → `StIdle` |

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Chuyển message | `START`, `LEN > 0` | Như mục Giao dịch | AXIS đủ beat; `done`; ngắt | Phụ thuộc bộ nhớ và `tready` |
| OP-002 LEN = 0 | `START`, `LEN = 0` | Không chuyển | `done`, `err` | 1 cycle |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | Một burst 4 beat | `m_ar*`, `m_r*`, `msg_*` | TBD-004 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Không có đệm: R đi thẳng ra AXIS. Một burst outstanding nên giữa hai burst có khoảng trống (AR → beat đầu). Thông lượng tối đa trong một burst là 1 word/cycle; với `DmaMaxBurst = 16` hiệu suất bị giới hạn bởi độ trễ AR; chưa đo (TBD-005).

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài các thanh ghi.

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Nguồn duy nhất: `rtl/dma/dma_regs.yml` (D25), sinh `rtl/dma/dma_reg_pkg.sv`, `rtl/dma/dma_reg_top.sv` (APB4 Completer), `sw/include/dma_regs.h` và bảng dưới đây bằng `util/reggen`. Base `0x5001_0000`, cửa sổ dùng 64 byte (`addr_width` = 6).

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/dma/dma_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `SRC_ADDR` | Địa chỉ nguồn trong bộ nhớ (căn 4 byte; hai bit thấp bị bỏ qua) |
| `0x004` | `LEN` | Độ dài message (byte). LEN = 0: không chuyển, STATUS.err = 1 |
| `0x008` | `TUSER_LO` | tuser của cụm SHA-256, bit 31:0 (mục 9.1 spec SoC); giữ suốt message |
| `0x00c` | `TUSER_HI` | tuser của cụm SHA-256, bit 52:32 |
| `0x010` | `CTRL` | Điều khiển |
| `0x014` | `STATUS` | Trạng thái của lần chuyển gần nhất |
| `0x018` | `BYTES_DONE` | Số byte đã đẩy ra AXIS trong lần chuyển hiện tại hoặc gần nhất |
| `0x01c` | `INTR_STATE` | Cờ ngắt (w1c); irq_o = OR của (INTR_STATE & INTR_ENABLE) (D55) |
| `0x020` | `INTR_ENABLE` | Mặt nạ ngắt |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `SRC_ADDR` | `addr` | 31:0 | RW | `0x0` | địa chỉ byte đầu của message |
| `LEN` | `len` | 31:0 | RW | `0x0` | số byte của message |
| `TUSER_LO` | `lo` | 31:0 | RW | `0x0` | tuser[31:0] |
| `TUSER_HI` | `hi` | 20:0 | RW | `0x0` | tuser[52:32] |
| `CTRL` | `start` | 0 | W1P | `0x0` | ghi 1: bắt đầu chuyển (bỏ qua nếu đang bận) |
| `STATUS` | `err` | 2 | RO | `0x0` | có beat đọc trả RRESP lỗi, hoặc LEN = 0 (xóa khi START); vẫn đẩy đủ beat để giữ khung message |
| `STATUS` | `done` | 1 | RO | `0x0` | đã chuyển xong (xóa khi START) |
| `STATUS` | `busy` | 0 | RO | `0x0` | đang chuyển |
| `BYTES_DONE` | `count` | 31:0 | RO | `0x0` | byte đã chuyển |
| `INTR_STATE` | `done` | 0 | W1C | `0x0` | lần chuyển kết thúc (kể cả có lỗi) |
| `INTR_ENABLE` | `done` | 0 | RW | `0x0` | cho phép ngắt khi chuyển xong |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. (Tùy chọn) ghi `INTR_ENABLE.done = 1`.
2. Ghi `SRC_ADDR`, `LEN`, `TUSER_LO`, `TUSER_HI`.
3. Ghi `CTRL.start = 1`.
4. Chờ `STATUS.done = 1` hoặc ngắt; đọc `STATUS.err` (nếu 1: bỏ kết quả message), `BYTES_DONE`.
5. Ghi 1 vào `INTR_STATE.done` để xóa ngắt.

## Kết nối thanh ghi với thiết kế

`reg2hw.src_addr_addr`, `reg2hw.len_len`, `{reg2hw.tuser_hi_hi, reg2hw.tuser_lo_lo}` và xung `reg2hw.ctrl_start` vào `dma_engine`; `hw2reg.status_*`, `hw2reg.bytes_done_count` ra từ lõi; xung `done_pulse_o` đặt `hw2reg.intr_state_done_set`.

## Hành vi truy cập bus

Theo reggen (APB4 Completer, 0 wait state): `PSLVERR` khi địa chỉ không có thanh ghi, `PADDR[1:0] ≠ 0`, hoặc ghi với `PSTRB ≠ 1111`. Qua `axi_apb_bridge`: `SLVERR` trên B/R.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | `RRESP ≠ OKAY` ở một beat đọc | `STATUS.err = 1`; vẫn đủ beat | `INTR_STATE.done` như bình thường | `START` kế | Không áp dụng |
| ERR-002 | `LEN = 0` | `STATUS.done = 1`, `STATUS.err = 1`; không phát ngắt | Không | `START` kế | Không áp dụng |
| ERR-003 | Bộ nhớ không trả `R` | DMA treo ở `StData`, không có timeout | Không | Reset; timeout: TBD-002 | Không áp dụng |
| ERR-004 | Ghi thanh ghi sai (strobe, địa chỉ) | `SLVERR` | Không | Không cần | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh` (cấu hình `dma`).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | **79,29 MHz** — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit | 671 LE / 385 FF, 0 M9K (gồm `axi_apb_bridge` và `dma_reg_top`) | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=dma` sạch: Verilator `-Wall` (waiver có lý do trong `lint/dma.vlt`), Icarus elaborate, Verible (luật lowRISC), định dạng. `dma.sv` dùng Emacs verilog-mode AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `dma` | Top | – | CLK-SYS / RST-SYS | Mọi cổng |
| `axi_apb_bridge` | Cổng thanh ghi AXI → APB | `u_bridge` | CLK-SYS / RST-SYS | IF-REG |
| `dma_reg_top` | Thanh ghi (reggen) | `u_reg_top` | CLK-SYS / RST-SYS | APB |
| `dma_engine` | Lõi | `u_engine` | CLK-SYS / RST-SYS | IF-MEM, IF-MSG |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

`AxiMaster` (cổng thanh ghi) và `AxiRamRead` (bộ nhớ nguồn, `cocotbext-axi`, D96) qua wrapper `dv/dma/dma_tb.sv`; bộ nhận AXIS tự viết ghi từng beat và kiểm payload ổn định; monitor AR kiểm burst. Mô hình mong đợi: byte-swap theo từng word Python.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-DM1 | REQ-FUNC-001…003, 007 | `test_dm1_basic`: 64 byte | AXIS đúng, `STATUS`, `BYTES_DONE` | Có định hướng | b16, b1, b5 |
| TEST-DM2 | REQ-FUNC-001, 003, 007 | `test_dm2_partial_last_word`: 1, 2, 3, 5, 6, 7, 9, 13, 4, 8 byte | `tkeep` dồn trái, số beat đúng | Biên | như trên |
| TEST-DM3 | REQ-FUNC-004 | `test_dm3_burst_split`: 1 KB, cắt ngang biên 4 KB, 4103 byte, 1 byte | Burst hợp lệ, liên tục, tổng beat đúng | Biên | như trên |
| TEST-DM4 | REQ-IF-001 | `test_dm4_backpressure`: `tready` 50%, AR/R chậm | Dữ liệu đúng, payload ổn định | Ngẫu nhiên | như trên |
| TEST-DM5 | REQ-FUNC-005 | `test_dm5_read_error`: ép `RRESP` lỗi | Đủ beat, `err = 1`, một `tlast`; START sau xóa `err` | Có định hướng | như trên |
| TEST-DM6 | REQ-FUNC-006 | `test_dm6_zero_len`: `LEN = 0` | Không AR/AXIS; `done`, `err`; không ngắt | Biên | như trên |
| TEST-DM7 | REQ-FUNC-006, 008 | `test_dm7_start_busy_and_irq`: START khi bận, đổi thanh ghi khi bận, ngắt, w1c, chuyển lần hai | Bỏ qua START; lần chuyển đúng; ngắt đúng | Có định hướng | như trên |
| TEST-DM8 | REQ-IF-002 | `test_dm8_registers`: reset, đọc/ghi lại, `TUSER_HI` 21 bit, strobe lỗi, địa chỉ lạ | Đúng giá trị; `SLVERR` | Có định hướng | như trên |
| TEST-DM9 | REQ-RST-001 | `test_dm9_reset_midflight`: reset giữa lúc chuyển | Về rảnh; dùng lại được | Có định hướng | như trên |
| CFG-BAD | REQ-CFG-001 | `bad_burst0`, `bad_burst17` | Bị từ chối | `_expect: elab_fail` | – |

## Mô hình tham chiếu và vector chính thức

Mô hình Python (đảo byte, `tkeep`) trong testbench và `AxiRamRead` của `cocotbext-axi`. Test tích hợp DMA → `sha256_cluster` so digest với `hashlib` (TEST-DI1, mục Kết quả). Không có vector chính thức cho DMA.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA/formal cho DMA (TBD-006); kiểm AXIS/AR nằm trong monitor DV; chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/dma/dma_mutants.yml`; chạy `make mutate IP=dma` (cấu hình b16, b5).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| D1 | Không đảo byte | D1: b16: 9/9 test FAIL |
| D2 | `tlast` ở `rlast` của mỗi burst | D2: b16: 7/9 test FAIL |
| D3 | `tkeep` beat cuối 1 byte sai | D3: b16: 8/9 test FAIL |
| D4 | Số word làm tròn xuống | D4: b16: 8/9 test FAIL |
| D5 | `last_bytes` không trừ 1 | D5: b16: 9/9 test FAIL |
| D6 | Burst không giới hạn 4 KB | D6: b16: 7/9 test FAIL |
| D7 | Burst không giới hạn `DmaMaxBurst` | D7: b16: 0/9 test FAIL; b5: 9/9 test FAIL |
| D8 | Burst không giới hạn số beat còn lại | D8: b16: 8/9 test FAIL |
| D9 | `RRESP` lỗi không đặt `err` | D9: b16: 5/9 test FAIL |
| D10 | Địa chỉ burst kế không tăng | D10: b16: 7/9 test FAIL |
| D11 | `BYTES_DONE` đếm sai ở beat cuối | D11: b16: 8/9 test FAIL |
| D12 | `rready` không phụ thuộc `tready` | D12: b16: 6/9 test FAIL |
| D13 | `LEN = 0` không đặt `err` | D13: b16: 4/9 test FAIL |
| D14 | Không chờ `arready` | D14: b16: 6/9 test FAIL |
| D15 | `tuser` không được chốt | D15: b16: 9/9 test FAIL |
| D16 | `irq` không xét `INTR_ENABLE` | D16: b16: 3/9 test FAIL |

## Kết quả

Nguồn: `results/sim/dma/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-15 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | dma | Icarus 13.0 | b16, b1, b5 (9 test mỗi cấu hình); `bad_burst0`, `bad_burst17` | 9 × 3 + 2 | 0 |
| full | dma | Verilator 5.054 | như trên | 9 × 3 + 2 | 0 |
| full | integ (DMA → `sha256_cluster`) | Icarus 13.0, Verilator 5.054 | n2, n4b1 (TEST-DI1) | 1 × 2 (TEST-DI1) | 0 |
| mutation | dma | Icarus 13.0 | b16, b5 | 16/16 mutant bị bắt | 0 lọt |

TEST-DI1 (`dv/dma/test_dma_cluster.py`): DMA đọc message 1, 55, 56, 63, 64, 65, 119, 1000, 4096, 5000 byte từ RAM (kể cả cắt ngang biên 4 KB), `sha256_cluster` thật băm; digest, `frame_id`, `stream_id`, `len` khớp `hashlib`. Đây là bằng chứng thứ tự byte, `tkeep`, `tlast`, `tuser` của DMA khớp hợp đồng của cluster.

Lint (`make lint IP=dma`): sạch ở cả 4 bước.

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

`m_rready_o` phụ thuộc tổ hợp vào `msg_tready_i`, và `msg_tvalid_o` vào `m_rvalid_i`: đường R → AXIS → `tready` của cluster → `rready` quay lại crossbar là đường tổ hợp xuyên qua DMA; bên tích hợp **PHẢI** tính đường này vào ngân sách timing của SoC.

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
| Ranh giới bảo mật, mô hình đe dọa | DMA đọc được mọi vùng mà crossbar cho phép; firmware tin cậy; không có IOMMU hay vùng cấm | Không áp dụng |
| Độ tin cậy | Lỗi đọc vẫn giữ khung message; không có timeout nếu bộ nhớ không trả R (ERR-003) | REQ-FUNC-005 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `dma_engine` | TEST-DM1…DM4; D4, D10 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-002 | `msg_tdata_o` | TEST-DM1…DM4; D1 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-003 | `msg_tkeep_o`, `msg_tlast_o`, `tuser_q` | TEST-DM1, DM2; D2, D3, D5, D15 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-004 | `burst_len` | Monitor AR, TEST-DM3; D6, D7, D8 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-005 | `err_q` | TEST-DM5; D9 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-006 | FSM (`StIdle`) | TEST-DM6, DM7; D13 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-007 | `bytes_q`, `done_q` | TEST-DM1, DM2, DM7; D11 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-FUNC-008 | `dma.sv` (`irq_o`) | TEST-DM7; D16 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-IF-001 | `m_rready_o`, `msg_tvalid_o` | TEST-DM4; D12, D14 | Mô phỏng, mutation | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-IF-002 | `axi_apb_bridge`, `dma_reg_top` | TEST-DM8 | Mô phỏng | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-CFG-001 | `g_bad_burst` | `bad_burst0`, `bad_burst17` | Elaboration | – | PASS (`results/sim/dma/summary.csv`) |
| REQ-RST-001 | thanh ghi | TEST-DM9 | Mô phỏng | Mọi | PASS (`results/sim/dma/summary.csv`) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | b16 | Đạt: 79,29 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock | Không có CDC | Đã chốt |
| ASM-002 | Giả định | Bộ nhớ trả R trong thời gian hữu hạn | Không treo | Đã chốt |
| D55 | Quyết định | Quy ước `INTR_STATE`/`INTR_ENABLE`, ngắt mức | Thanh ghi và `irq_o` | Đã chốt |
| D94 | Quyết định | DMA tối giản (một kênh, MEM2STREAM, không SG) | Phạm vi IP | Đã chốt |
| D95 | Quyết định | Thanh ghi ở S4, qua `axi_apb_bridge` và reggen | Kiến trúc cổng thanh ghi | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-001 | Chưa quyết | Scatter-gather, `MEM2MEM`, `STREAM2MEM`, nhiều kênh | Mở rộng sau lần chạy board đầu | Sau D44 |
| TBD-002 | Chưa quyết | Timeout khi bộ nhớ không trả R; ngắt lỗi riêng | Chống treo | Sau lần chạy board đầu |
| TBD-003 | Chưa quyết | Đối chiếu từng điều khoản IHI 0022/0051 | Dẫn chứng | Trước khi nộp báo cáo |
| TBD-004 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-005 | Chưa quyết | Đo thông lượng thực tế (word/cycle) trên SoC | Hiệu năng | Khi có top FPGA |
| TBD-006 | Chưa quyết | SVA/formal cho DMA | Kiểm chứng | Nếu cần |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| MEM2STREAM | Chuyển từ bộ nhớ ra luồng AXIS |
| Beat | Một lần truyền 32 bit trên kênh AXI/AXIS |
| `tkeep` dồn trái | Các byte hợp lệ của beat cuối nằm ở byte cao (`tdata[31:24]` đầu tiên) |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D55, D94, D95, D97 trong `notes/decisions.md`.
