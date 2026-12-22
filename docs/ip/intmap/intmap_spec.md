---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả thiết kế khối"
title: "intmap"
subtitle: "Gom ngắt mức vào irq_fast_i của Ibex và một ngắt phần mềm"
doc_id: "BLK-INTMAP-001"
version: "0.1"
date: "2026-12-15"
status: "Bản nháp"
author:
  - "Phạm Chí Đạt"
ip_name: "intmap"
ip_version: "0.1.0"
ip_status: "draft"
manifest: "rtl/intmap/intmap.yml"
landscape: true
revisions:
  - version: "0.1"
    date: "2026-12-15"
    author: "Phạm Chí Đạt"
    change: "Tạo tài liệu theo template BLK (D29) cho intmap (D86, D90)"
---

**Mục đích:** hợp đồng thiết kế mang tính quy phạm cho kiến trúc, RTL, kiểm chứng và tích hợp của IP `intmap`.

**Từ quy phạm:** **PHẢI** = bắt buộc và kiểm chứng được; **NÊN** = khuyến nghị; **CÓ THỂ** = tùy chọn. Mã định danh: `FEAT` tính năng · `CFG` cấu hình · `REQ` yêu cầu · `INV` bất biến · `OP` thao tác · `ERR` lỗi · `PPA` hiệu năng/diện tích · `TEST-IM*` test của bench `intmap` · `I*` mutant · `ASM` giả định · `TBD` chưa quyết · `REF` tài liệu · `Dxx` quyết định trong `notes/decisions.md`.

# Mục đích, phạm vi và bối cảnh sản phẩm

## Mục đích và phạm vi

`intmap` thay PLIC và CLINT (đã bỏ, D86): gom các ngắt mức của ngoại vi thành `irq_fast_i[14:0]` của Ibex theo mặt nạ `ENABLE`, và cung cấp một bit ngắt phần mềm `irq_software_o`. Ngắt thời gian của Ibex lấy từ TIMER (`irq_timer_o`, D91); `irq_external_i` của Ibex nối 0 ở top.

Hành vi quan sát được:

- `irq_fast_o[i] = irq_i[i] & ENABLE[i]` (tổ hợp, mức); không chốt: ngắt giữ cho tới khi IP nguồn hạ mức.
- `RAW` đọc `irq_i`; `STATUS` đọc `RAW & ENABLE`.
- `SW_IRQ.set = 1` đặt `irq_software_o = 1` (mức); firmware ghi 0 để xóa.

**Bao gồm:** mặt nạ, thanh ghi, ngắt phần mềm. **Không bao gồm:** ưu tiên, ngưỡng, claim/complete (Ibex tự có cơ chế `mcause` cho `irq_fast`), chốt cờ, đồng bộ clock (IP nguồn đồng bộ trước khi đưa vào), `irq_external_i`, ngắt không che (NMI).

## Giả định triển khai

| Mục | Đặc tả |
|---|---|
| SoC / loại sản phẩm | SoC RISC-V + cụm SHA-256, FPGA trước (D97) |
| Công nghệ / thư viện | FPGA EP4CE22F17C6 (D7); thuần logic và thanh ghi |
| Chế độ hoạt động và tải | Cấu hình ngắt một lần lúc khởi động; ngắt là mức |
| Bối cảnh bảo mật / đặc quyền | Không kiểm quyền (mọi truy cập APB hợp lệ được chấp nhận) |
| Phụ thuộc bên ngoài | `apb_pkg`, `reggen` |

## Tóm tắt tính năng

| Mã tính năng | Tính năng | Bắt buộc / tùy chọn | Điều kiện cấu hình | Yêu cầu |
|---|---|---|---|---|
| FEAT-001 | Che ngắt mức theo `ENABLE` | Bắt buộc | Luôn có | REQ-FUNC-001 |
| FEAT-002 | Thanh ghi `RAW`, `STATUS` (chỉ đọc) | Bắt buộc | Luôn có | REQ-FUNC-002 |
| FEAT-003 | Ngắt phần mềm | Bắt buộc | Luôn có | REQ-FUNC-003 |

## Ứng dụng thực tế của tính năng

| Mã tính năng | Ứng dụng thực tế | Ứng dụng cần gì | Giá trị điển hình | Hậu quả nếu thiếu/sai | Yêu cầu | Nguồn |
|---|---|---|---|---|---|---|
| FEAT-001 | Firmware chỉ cho UART, TIMER, SHA và DMA gây ngắt | Bật/tắt từng nguồn | 15 nguồn | Ngắt không mong muốn làm CPU nhảy vào trình xử lý | REQ-FUNC-001 | D86, D90 |
| FEAT-002 | Trình xử lý ngắt đọc `STATUS` để biết nguồn | Biết nguồn đang kích hoạt | 1 lần đọc | Phải dò từng IP | REQ-FUNC-002 | D86 |
| FEAT-003 | Một lõi gọi trình xử lý của mình (RTOS, kiểm thử) | Ngắt do phần mềm | 1 bit | Không kích được ngắt thử | REQ-FUNC-003 | D86 |

# Tài liệu chuẩn và thứ tự ưu tiên

## Tài liệu chuẩn

| Mã | Tài liệu và phiên bản | Điều khoản áp dụng | Ghi chú / thẩm quyền |
|---|---|---|---|
| REF-001 | ARM IHI 0024 Issue E (APB4); `docs/references/specs/IHI0024E_amba_apb_architecture_spec.pdf` | Giao thức APB4 Completer | Do `reggen` hiện thực (PSLVERR theo BLK của reggen) |
| REF-002 | `vendor/ibex/SPEC.md` (Ibex) | `irq_fast_i[14:0]`, `irq_software_i`: ngắt mức | Hợp đồng phía Ibex |

## Nguồn sự thật và xử lý mâu thuẫn

1. Chuẩn APB và hợp đồng của Ibex quy định giao thức.
2. Quyết định đã chốt (`notes/decisions.md`: D55, D86, D90) quy định hành vi riêng của sản phẩm.
3. Tài liệu này là hợp đồng của IP và **PHẢI** nhất quán với (1), (2) và guide đặt tên/viết mã (D22).
4. Danh sách file, tham số, clock, reset, giao tiếp: nguồn duy nhất là manifest `rtl/intmap/intmap.yml` (D24); thanh ghi: `rtl/intmap/intmap_regs.yml` (D25).
5. Mâu thuẫn được giải quyết bằng một quyết định ghi trong `notes/decisions.md`.

## Tuyên bố tuân thủ

| Chuẩn | Phiên bản / profile | Vai trò hiện thực | Tùy chọn | Sai khác |
|---|---|---|---|---|
| AMBA APB4 | IHI 0024 Issue E | Completer (do `reggen`) | `PSTRB`, `PSLVERR` | `PREADY = 1` (không wait state) |

# Yêu cầu và truy vết

| Mã | Yêu cầu (PHẢI / NÊN / CÓ THỂ) | Nguồn | Áp dụng cho | Phương pháp kiểm chứng |
|---|---|---|---|---|
| REQ-FUNC-001 | `irq_fast_o[i]` **PHẢI** bằng `irq_i[i] & ENABLE[i]` ở mọi cycle (tổ hợp, mức, không chốt); `ENABLE` **PHẢI** rộng 15 bit, reset về 0. | D86, D90 | Mọi cấu hình | Mô phỏng: TEST-IM1, IM2, IM5; mutant I1, I2, I4, I7 |
| REQ-FUNC-002 | `RAW` **PHẢI** đọc đúng `irq_i` (không che); `STATUS` **PHẢI** đọc `irq_i & ENABLE` (bằng `irq_fast_o`); ghi vào `RAW`, `STATUS` **PHẢI** bị bỏ qua, không lỗi. | D86 | Mọi cấu hình | Mô phỏng: TEST-IM1, IM2; mutant I3, I6 |
| REQ-FUNC-003 | `irq_software_o` **PHẢI** bằng `SW_IRQ.set` (mức), độc lập `ENABLE` và `irq_i`; reset về 0. | D86 | Mọi cấu hình | Mô phỏng: TEST-IM3; mutant I5, I8 |
| REQ-IF-001 | Giao tiếp thanh ghi **PHẢI** theo reggen: `PSLVERR` cho địa chỉ trống, `PADDR[1:0] ≠ 0`, ghi với `PSTRB ≠ 1111`; giao dịch lỗi không đổi thanh ghi. | REF-001, D25 | Mọi cấu hình | Mô phỏng: TEST-IM4, IM5 |
| REQ-CFG-001 | Khi `NumSources ≠ 15`, elaboration **PHẢI** dừng với thông báo lỗi. | D90 | Mọi cấu hình | Mô phỏng: config `bad_sources` (`_expect: elab_fail`) |
| REQ-RST-001 | Sau `rst_ni` về 0, `ENABLE = 0`, `SW_IRQ = 0`, `irq_fast_o = 0`, `irq_software_o = 0`. | D22 | Mọi cấu hình | Mô phỏng: TEST-IM1, IM5 |
| REQ-PPA-001 | Trên FPGA `intmap` **PHẢI** đạt Fmax ≥ 50 MHz (D27) ở Slow 85C. | D27 | FPGA | Tổng hợp Quartus: PPA-001 |

# Tính năng và cấu hình

| Mã cấu hình | Tính năng bật | Tính năng tắt | Giao tiếp / độ rộng | Mục đích sử dụng | Mục tiêu kiểm chứng |
|---|---|---|---|---|---|
| CFG-15 | FEAT-001…003 | – | 15 nguồn | Cấu hình duy nhất (khớp `irq_fast_i` của Ibex) | Mô phỏng Icarus + Verilator, mutation, tổng hợp |
| CFG-BAD | – | – | `NumSources ≠ 15` | Bị từ chối lúc elaborate | `_expect: elab_fail` |

# Kiến trúc

## Tổng quan và trách nhiệm của các khối

| Khối | Trách nhiệm | Vào / ra | Miền clock/reset | Trạng thái / lưu trữ |
|---|---|---|---|---|
| `intmap_reg_top` | Khối thanh ghi APB do reggen sinh | APB, `reg2hw`, `hw2reg` | CLK-SYS / RST-SYS | `ENABLE` (15 bit), `SW_IRQ` (1 bit) |
| Che ngắt (`intmap.sv`) | `pending = irq_i & ENABLE`; nối `irq_fast_o`, `STATUS`, `irq_software_o` | `irq_i`, `reg2hw` | Tổ hợp | Không |

## Block diagram

![intmap — vẽ cho đồ án từ rtl/intmap/intmap.sv (nguồn docs/ip/intmap/intmap_block.dgm.yml)](intmap_block.svg){width=87%}

## Giao dịch và luồng dữ liệu

1. Firmware ghi `ENABLE` cho các nguồn muốn dùng.
2. IP nguồn nâng mức `irq_i[i]`; nếu `ENABLE[i] = 1`, `irq_fast_o[i] = 1` ngay cycle đó và Ibex nhận ngắt (nếu `mie` cho phép).
3. Trình xử lý đọc `STATUS` để biết nguồn, xử lý ở IP nguồn (xóa cờ ở IP đó) để hạ mức `irq_i[i]`.
4. Ngắt phần mềm: firmware ghi `SW_IRQ.set = 1`; trình xử lý ghi 0 để xóa.

## Bất biến

| Mã | Bất biến | Kiểm chứng |
|---|---|---|
| INV-001 | `irq_fast_o = irq_i & ENABLE` ở mọi cycle | Monitor DV (so mô hình mỗi cycle) |
| INV-002 | `STATUS = irq_fast_o` | TEST-IM2 |

# Giao tiếp ngoài và cổng

## Danh mục giao tiếp

| Mã giao tiếp | Loại và phiên bản | Vai trò | Chiều tại biên IP | Miền clock | Bắt buộc / tùy chọn | Cấu hình |
|---|---|---|---|---|---|---|
| IF-APB | APB4 (`apb_req_t`, `apb_rsp_t`) | Completer, base `0x4000_8000` | Vào/ra | CLK-SYS | Bắt buộc | Mọi |
| IF-IRQ | 15 bit mức vào | Nhận ngắt | Vào | CLK-SYS (IP nguồn đã đồng bộ) | Bắt buộc | Mọi |
| IF-CPU | `irq_fast_o[14:0]`, `irq_software_o` | Tới Ibex | Ra | CLK-SYS | Bắt buộc | Mọi |

## Danh sách cổng đầy đủ

Khớp manifest và `rtl/intmap/intmap.sv`.

| Cổng | Chiều | Độ rộng | Ý nghĩa | Miền clock | Loại tín hiệu | Giá trị reset/nghỉ | Timing / lấy mẫu | Cấu hình |
|---|---|---|---|---|---|---|---|---|
| `clk_i` | vào | 1 | Clock đồng bộ duy nhất | – | Clock | – | Cạnh lên | Mọi |
| `rst_ni` | vào | 1 | Reset bất đồng bộ mức thấp | – | Reset | – | Bất đồng bộ | Mọi |
| `apb_req_i` | vào | struct `apb_req_t` | Yêu cầu APB4 | CLK-SYS | Giao thức | 0 | Cạnh lên | Mọi |
| `apb_rsp_o` | ra | struct `apb_rsp_t` | Phản hồi APB4 | CLK-SYS | Giao thức | – | Cạnh lên | Mọi |
| `irq_i` | vào | 15 | Nguồn ngắt mức | CLK-SYS | Ngắt | 0 | Tổ hợp tới `irq_fast_o` | Mọi |
| `irq_fast_o` | ra | 15 | Tới `irq_fast_i` của Ibex | CLK-SYS | Ngắt | 0 | Tổ hợp | Mọi |
| `irq_software_o` | ra | 1 | Tới `irq_software_i` của Ibex | CLK-SYS | Ngắt | 0 | Từ thanh ghi | Mọi |

## Hành vi giao thức

Theo reggen (APB4 Completer, 0 wait state, `PSLVERR` khi địa chỉ trống, `PADDR[1:0] ≠ 0`, hoặc ghi với `PSTRB ≠ 1111`). Cửa sổ dùng 16 byte (`addr_width` = 4): bốn thanh ghi ở `0x0`, `0x4`, `0x8`, `0xC`; các bit địa chỉ cao hơn do `apb_interconnect_wrapper` giải mã, khối bỏ qua chúng.

## Ngắt và sự kiện

| Tín hiệu / sự kiện | Cực tính | Điều kiện bật | Điều kiện xóa | Mask / ưu tiên | Đi qua miền clock | Trạng thái reset |
|---|---|---|---|---|---|---|
| `irq_fast_o[i]` | Mức cao | `irq_i[i] & ENABLE[i]` | `irq_i[i]` hạ hoặc `ENABLE[i] = 0` | `ENABLE` | Không | 0 |
| `irq_software_o` | Mức cao | `SW_IRQ.set = 1` | Ghi `SW_IRQ.set = 0` | Không | Không | 0 |

## Hợp đồng tích hợp

| Mục | Phát biểu | Trạng thái |
|---|---|---|
| Nguồn ngắt | IP nguồn **PHẢI** đưa ngắt mức đã đồng bộ `clk_i` và giữ tới khi firmware xóa cờ ở chính IP đó. | Đã chốt |
| Chỉ số nguồn | Bảng nguồn (mục 11.1 SPEC SoC): 0 UART, 1 GPIO, 2 TIMER, 3 SPI, 4 SD, 5 SHA, 6 DMA, 7 MAC RX, 8 VGA vsync, 9 MAC error, 10…14 dự trữ. Nguồn vắng mặt **PHẢI** nối 0. | Đã chốt; bảng sinh tự động: TBD-001 |
| Ibex | `irq_fast_o` nối `irq_fast_i`, `irq_software_o` nối `irq_software_i`; `irq_timer_i` từ TIMER (D91); `irq_external_i` nối 0. | Đã chốt |

# Clock, reset và nguồn

## Miền clock

| Miền | Cổng clock | Cạnh | Dải tần số | Nguồn | Quan hệ với miền khác | Chính sách gating |
|---|---|---|---|---|---|---|
| CLK-SYS | `clk_i` | Lên | 50 MHz (D27) | PLL0 của SoC | Một miền duy nhất | Không gating |

## Tín hiệu đi qua miền clock (CDC)

| Mã | Từ → tới | Tín hiệu | Cách đồng bộ | Kiểm chứng |
|---|---|---|---|---|
| Không áp dụng: một miền clock; `irq_i` do IP nguồn đồng bộ | | | | |

## Miền reset và trình tự

| Mã reset | Cổng | Cực tính | Đồng bộ / bất đồng bộ | Phạm vi | Nhả reset | Giá trị reset |
|---|---|---|---|---|---|---|
| RST-SYS | `rst_ni` | Tích cực mức thấp | Bất đồng bộ | `ENABLE`, `SW_IRQ` | Đồng bộ với CLK-SYS ở mức hệ thống | 0 |

## Power intent

Không áp dụng ở mức IP.

# Tham số và cấu hình elaboration

Nguồn duy nhất: mục `parameters` trong manifest (D24).

| Tham số | Mục đích | Mặc định | Giá trị hợp lệ | Đơn vị | Phụ thuộc | Ảnh hưởng (cổng, hành vi, timing, coverage) |
|---|---|---|---|---|---|---|
| `NumSources` | Số nguồn ngắt | 15 | 15 (REQ-CFG-001) | nguồn | – | Độ rộng `irq_i`, `irq_fast_o` |

# Biểu diễn dữ liệu và số học

| Đại lượng | Độ rộng | Mã hóa / dải | Mở rộng / cắt | Tràn / bão hòa |
|---|---|---|---|---|
| `ENABLE`, `RAW`, `STATUS` | 15 | Một bit mỗi nguồn | Ghi `ENABLE` cắt về 15 bit | – |
| `SW_IRQ.set` | 1 | – | – | – |

# Hành vi chức năng chi tiết

## Chế độ và chuyển trạng thái

Không có FSM. Trạng thái là `ENABLE` và `SW_IRQ`.

## Thao tác

| Mã thao tác | Đầu vào / điều kiện trước | Ngữ nghĩa xử lý | Kết quả / hoàn tất | Độ trễ / thứ tự |
|---|---|---|---|---|
| OP-001 Che ngắt | `irq_i`, `ENABLE` | `irq_fast_o = irq_i & ENABLE` | Ngắt tới Ibex | Tổ hợp (0 cycle) |
| OP-002 Ngắt phần mềm | Ghi `SW_IRQ` | `irq_software_o = SW_IRQ.set` | Ngắt mức | 1 cycle sau ghi |

## Hành vi theo cycle

| Mã waveform | Chức năng / thao tác | Kịch bản | Tín hiệu | Hình |
|---|---|---|---|---|
| WF-001 | OP-001 | `ENABLE[i]` bật, `irq_i[i]` lên rồi xuống | `irq_i`, `ENABLE`, `irq_fast_o` | TBD-002 (chưa vẽ) |

## Phân xử, đệm và thông lượng

Không có phân xử và đệm: mọi nguồn được xử lý song song. Ưu tiên giữa các nguồn do Ibex quyết định (`mcause`).

## Bộ nhớ và lưu trữ

Không có bộ nhớ ngoài các thanh ghi.

# Thanh ghi và mô hình lập trình

## Nguồn đặc tả thanh ghi

Nguồn duy nhất: `rtl/intmap/intmap_regs.yml` (D25), sinh `rtl/intmap/intmap_reg_pkg.sv`, `rtl/intmap/intmap_reg_top.sv` (APB4 Completer), `sw/include/intmap_regs.h` và bảng dưới đây bằng `util/reggen`. Base `0x4000_8000`, cửa sổ dùng 16 byte (`addr_width` = 4).

<!-- BEGIN GENERATED: regs -->
*Bảng sinh tự động từ `rtl/intmap/intmap_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*

| Offset | Thanh ghi | Mô tả |
|---|---|---|
| `0x000` | `RAW` | Mức hiện tại của 15 nguồn ngắt (chỉ đọc, không chốt) |
| `0x004` | `ENABLE` | Mặt nạ: bit i = 1 cho phép nguồn i vào irq_fast_o |
| `0x008` | `STATUS` | Nguồn đang kích hoạt: RAW & ENABLE (chỉ đọc); cũng là giá trị của irq_fast_o |
| `0x00c` | `SW_IRQ` | Ngắt phần mềm (irq_software_o) |

| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |
|---|---|---|---|---|---|
| `RAW` | `level` | 14:0 | RO | `0x0` | bit i = mức nguồn i (bảng nguồn ở SPEC SoC mục 11.1: 0 UART, 1 GPIO, 2 TIMER, 3 SPI, 4 SD, 5 SHA, 6 DMA, 7 MAC RX, 8 VGA vsync, 9 MAC error, 10..14 dự trữ) |
| `ENABLE` | `mask` | 14:0 | RW | `0x0` | cho phép từng nguồn |
| `STATUS` | `pending` | 14:0 | RO | `0x0` | RAW & ENABLE |
| `SW_IRQ` | `set` | 0 | RW | `0x0` | 1 = irq_software_o = 1 (mức); firmware ghi 0 để xóa |
<!-- END GENERATED: regs -->

## Trình tự lập trình

1. Ghi `ENABLE` các nguồn cần dùng.
2. Bật `mie` tương ứng trong Ibex (CSR) và `mstatus.MIE`.
3. Trong trình xử lý: đọc `STATUS`; xử lý và xóa cờ ở IP nguồn; (ngắt phần mềm) ghi `SW_IRQ.set = 0`.

## Kết nối thanh ghi với thiết kế

`reg2hw.enable_mask` vào khối che; `hw2reg.raw_level` = `irq_i`; `hw2reg.status_pending` = `irq_i & ENABLE`; `reg2hw.sw_irq_set` ra `irq_software_o`.

## Hành vi truy cập bus

Theo reggen: `PSLVERR` khi địa chỉ không có thanh ghi, `PADDR[1:0] ≠ 0`, hoặc ghi với `PSTRB ≠ 1111`.

# Xử lý lỗi và khôi phục

| Mã lỗi | Điều kiện phát hiện | Phản hồi quan sát được | Ngắt | Xóa / khôi phục | Sau reset |
|---|---|---|---|---|---|
| ERR-001 | Truy cập APB sai (địa chỉ, thẳng hàng, strobe) | `PSLVERR = 1`, thanh ghi không đổi | Không | Không cần | Không áp dụng |
| ERR-002 | `NumSources ≠ 15` | Elaboration dừng | Không | Sửa tham số | Không áp dụng |

# Hiệu năng, công suất và diện tích

Điều kiện đo FPGA: sv2v → Quartus Prime Lite 24.1 Build 1077, EP4CE115F29C7 (số đo trước D107, chưa đo lại trên EP4CE22F17C6), ràng buộc 50 MHz (D27), virtual pin, Fmax ở Slow 1200 mV 85°C. Nguồn: `results/syn_fpga/ip_summary.csv`, script `fpga/de0-nano/synth_ip/run.sh` (cấu hình `intmap`).

| Mã | Chỉ số | Mục tiêu / giới hạn | Điều kiện | Cách đo | Kết quả đo (nguồn `results/`) | Cứng / mục tiêu |
|---|---|---|---|---|---|---|
| PPA-001 | Fmax | ≥ 50 MHz (D27) | FPGA, Slow 85C | Quartus STA | **1 223,99 MHz** (đường thanh ghi → thanh ghi rất ngắn; ràng buộc 50 MHz) — đạt | Cứng (REQ-PPA-001) |
| PPA-002 | Diện tích logic | Nhỏ | FPGA | Quartus fit | 57 LE / 16 FF, 0 M9K | Mục tiêu |

# Hợp đồng hiện thực RTL

## Chuẩn viết mã bắt buộc

Guide `docs/guidelines/naming_and_coding.md` (D22, dựa trên lowRISC). `make lint IP=intmap` sạch: Verilator `-Wall` (waiver có lý do trong `lint/intmap.vlt`), Icarus elaborate, Verible (luật lowRISC), định dạng. `intmap.sv` dùng Emacs verilog-mode AUTO (`util/vauto.sh`).

## Phân cấp RTL

| Module | Trách nhiệm | Cha / instance | Miền clock/reset | Giao tiếp |
|---|---|---|---|---|
| `intmap` | Top, che ngắt | – | CLK-SYS / RST-SYS | IF-APB, IF-IRQ, IF-CPU |
| `intmap_reg_top` | Thanh ghi (reggen) | `u_reg_top` | CLK-SYS / RST-SYS | APB |

## Giả định tổng hợp

Không latch; reset bất đồng bộ; không bộ nhớ khối.

# Đặc tả kiểm chứng

## Phạm vi và chiến lược

Mô hình tham chiếu Python viết độc lập với RTL, so từng cycle ở sườn xuống: `irq_fast_o`, `irq_software_o` và dữ liệu đọc/`PSLVERR` của APB (`dv/intmap/test_intmap.py`, bộ lái `dv/common/apb_master.py`). Kiểm tham số sai bằng `_expect: elab_fail`.

| Mã test | Yêu cầu | Kịch bản / kích thích | Kết quả mong đợi | Loại test | Cấu hình |
|---|---|---|---|---|---|
| TEST-IM1 | REQ-FUNC-001, 002, REQ-RST-001 | `test_im1_reset_and_regs`: giá trị reset; ghi/đọc `ENABLE` (15 bit), `SW_IRQ` (1 bit); ghi vào `RAW`, `STATUS` | Đúng; ghi vào thanh ghi chỉ đọc bị bỏ qua, không lỗi | Có định hướng | default |
| TEST-IM2 | REQ-FUNC-001, 002 | `test_im2_masking`: 15 × 15 tổ hợp (`ENABLE` một bit × nguồn một bit), tất cả bật, rồi hạ | `irq_fast_o`, `RAW`, `STATUS` đúng; ngắt là mức | Có định hướng | default |
| TEST-IM3 | REQ-FUNC-003 | `test_im3_software_irq`: ghi 1 rồi 0 vào `SW_IRQ` | `irq_software_o` theo bit, độc lập `ENABLE` | Có định hướng | default |
| TEST-IM4 | REQ-IF-001 | `test_im4_apb_errors`: strobe một phần, địa chỉ lẻ | `PSLVERR`; thanh ghi không đổi | Có định hướng | default |
| TEST-IM5 | REQ-FUNC-001…003, REQ-RST-001 | `test_im5_random`: 1500 thao tác ngẫu nhiên (nguồn, `ENABLE`, `SW_IRQ`, đọc, reset) | Khớp mô hình từng cycle | Ngẫu nhiên (seed 3) | default |
| CFG-BAD | REQ-CFG-001 | `bad_sources` (`NumSources = 8`) | Bị từ chối | `_expect: elab_fail` | – |

## Mô hình tham chiếu và vector chính thức

Mô hình Python trong testbench (`Model`). Không có vector chính thức cho khối gom ngắt.

## Assertion và coverage

| Mã | Loại | Phát biểu / điểm coverage | Liên kết yêu cầu |
|---|---|---|---|
| Không có | – | Chưa có SVA và coverage chức năng (TBD-003); chất lượng test đo bằng mutation | – |

## Mutation test

Nguồn: `dv/intmap/intmap_mutants.yml`; chạy `make mutate IP=intmap` (cấu hình default).

| Mã | Lỗi cài vào | Test bắt được |
|---|---|---|
| I1 | Che ngắt bằng OR thay vì AND | default: 5/5 test FAIL |
| I2 | Mặt nạ đảo cực tính | default: 4/5 test FAIL |
| I3 | `RAW` trả giá trị đã che | default: 4/5 test FAIL |
| I4 | `irq_fast_o` không qua mặt nạ | default: 4/5 test FAIL |
| I5 | Ngắt phần mềm luôn 0 | default: 3/5 test FAIL |
| I6 | `STATUS` không che | default: 4/5 test FAIL |
| I7 | Nguồn 0 luôn được cho phép | default: 4/5 test FAIL |
| I8 | Ngắt phần mềm lấy từ `ENABLE.bit0` | default: 5/5 test FAIL |

## Kết quả

Nguồn: `results/sim/intmap/summary.csv` (commit và phiên bản simulator trong từng dòng; chạy ngày 2026-12-15 trên cây làm việc chưa commit), `results/syn_fpga/ip_summary.csv`.

| Suite | Bench | Simulator | Cấu hình | PASS | FAIL |
|---|---|---|---|---|---|
| full | intmap | Icarus 13.0 | default (5 test); `bad_sources` | 5 + 1 | 0 |
| full | intmap | Verilator 5.054 | như trên | 5 + 1 | 0 |
| mutation | intmap | Icarus 13.0 | default | 8/8 mutant bị bắt | 0 lọt |

Lint (`make lint IP=intmap`): sạch ở cả 4 bước.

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

`irq_fast_o` là tổ hợp từ `irq_i` và thanh ghi `ENABLE` (một cổng AND); bên tích hợp tính đường từ cờ ngắt của IP nguồn tới `irq_fast_i` của Ibex vào ngân sách.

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
| Ranh giới bảo mật, mô hình đe dọa | Không có phân quyền; firmware tin cậy | Không áp dụng |
| Độ tin cậy | Ngắt mức không chốt: không mất ngắt nếu IP nguồn giữ mức | REQ-FUNC-001 |

# Ma trận truy vết yêu cầu → kiểm chứng

| Mã yêu cầu | Module / vị trí RTL | Test / property | Phương pháp | Cấu hình | Trạng thái (từ `results/`) |
|---|---|---|---|---|---|
| REQ-FUNC-001 | `intmap.sv` (`pending`) | TEST-IM1, IM2, IM5; I1, I2, I4, I7 | Mô phỏng, mutation | Mọi | PASS (`results/sim/intmap/summary.csv`) |
| REQ-FUNC-002 | `hw2reg.raw_level`, `status_pending` | TEST-IM1, IM2; I3, I6 | Mô phỏng, mutation | Mọi | PASS (`results/sim/intmap/summary.csv`) |
| REQ-FUNC-003 | `irq_software_o` | TEST-IM3; I5, I8 | Mô phỏng, mutation | Mọi | PASS (`results/sim/intmap/summary.csv`) |
| REQ-IF-001 | `intmap_reg_top` | TEST-IM4, IM5 | Mô phỏng | Mọi | PASS (`results/sim/intmap/summary.csv`) |
| REQ-CFG-001 | `g_bad_sources` | `bad_sources` | Elaboration | – | PASS (`results/sim/intmap/summary.csv`) |
| REQ-RST-001 | thanh ghi | TEST-IM1, IM5 | Mô phỏng | Mọi | PASS (`results/sim/intmap/summary.csv`) |
| REQ-PPA-001 | toàn khối | PPA-001 | Tổng hợp Quartus | CFG-15 | Đạt: 1 223,99 MHz |

# Giả định, phụ thuộc và quyết định

| Mã | Loại | Nội dung | Ảnh hưởng | Trạng thái |
|---|---|---|---|---|
| ASM-001 | Giả định | Một clock; `irq_i` đã đồng bộ ở IP nguồn | Không có CDC | Đã chốt |
| D86 | Quyết định | Bỏ PLIC/CLINT, dùng `intmap` | Lý do tồn tại của IP | Đã chốt |
| D90 | Quyết định | `intmap` vào `irq_fast_i` | Đầu ra | Đã chốt |
| D97 | Quyết định | FPGA trước, ASIC hoãn | Không có phần ASIC | Đã chốt |
| TBD-001 | Chưa quyết | Bảng nguồn ngắt sinh từ `top_*.yml` (TBD-SOC-002) | Tài liệu | Khi có `top_*.yml` |
| TBD-002 | Chưa quyết | Waveform WaveDrom cho WF-001 | Tài liệu | Sau khi có hạ tầng WaveDrom |
| TBD-003 | Chưa quyết | SVA và coverage chức năng | Kiểm chứng | Nếu cần |

# Thuật ngữ

| Thuật ngữ / viết tắt | Định nghĩa |
|---|---|
| Ngắt mức | Ngắt giữ cao tới khi nguồn hạ; không chốt |
| `irq_fast_i` | 15 ngắt nhanh riêng của Ibex, có `mcause` riêng |

# Tài liệu làm cơ sở cho template

1. Template đặc tả thiết kế khối của đồ án (`docs/templates/blk/`, D29).
2. Guide đặt tên và viết mã của đồ án (`docs/guidelines/naming_and_coding.md`, D22), dựa trên lowRISC Verilog Coding Style Guide.
3. Quyết định D86, D90, D97 trong `notes/decisions.md`.
