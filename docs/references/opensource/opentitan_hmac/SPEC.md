---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "OpenTitan HMAC + prim_sha2"
subtitle: "Bộ tăng tốc HMAC/SHA-2 (256/384/512) của OpenTitan Earl Grey, CPU Ibex, bus TL-UL"
doc_id: "REF-OTHMAC-001"
version: "1.0"
date: "2026-12-14"
status: "Đã review"
author:
  - "Claude (soạn), người dùng (duyệt)"
ip_name: "hmac (hw/ip/hmac), prim_sha2 (hw/ip/prim/rtl/prim_sha2.sv)"
source_url: "https://github.com/lowRISC/opentitan"
commit: "0e1c0c6a1a6fb596832d490788db218b1d04ee09 (2026-12-10)"
clone_date: "2026-12-11 (sparse: chỉ HMAC + prim_sha2)"
upstream_author: "lowRISC CIC, dự án OpenTitan (Google và các đối tác)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: hw/ip/hmac/doc/hmac_block_diagram.svg, sha2_block_diagram.svg"
revisions:
  - version: "0.1"
    date: "2026-12-11"
    author: "Claude"
    change: "Tóm tắt đặc tả, so sánh kiến trúc, số đo tổng hợp cùng điều kiện (định dạng tự do)"
  - version: "1.0"
    date: "2026-12-14"
    author: "Claude"
    change: "Viết lại theo template chuẩn (D21); cập nhật số đo sau D18/D22 và kiến trúc cluster theo D27"
---

# Giới thiệu

## Mục đích

OpenTitan là **hệ thống đối chứng gần nhất** với đồ án: cũng dùng CPU Ibex cộng một bộ tăng tốc HMAC-SHA-2. Tài liệu này dùng để so sánh kiến trúc, và đối chứng diện tích/tốc độ của `sha256_engine` trên cùng chip, cùng tool, cùng ràng buộc (rule 4). Chỉ dùng để đối chiếu và trích dẫn, không đưa vào `hw/ip/` (rule 3).

## Phạm vi

Gồm IP `hmac` (các khối thanh ghi, HMAC core, FIFO) và engine `prim_sha2`. Phần đo lại (§8) chỉ tổng hợp `prim_sha2` (nén + padding), là phần tương ứng với `sha256_engine` của đồ án.

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| TL-UL | TileLink Uncached Lightweight (bus của OpenTitan) |
| `MultimodeEn` | Tham số bật SHA-384/512 trong `prim_sha2` (datapath 64 bit dùng chung) |
| wipe | Xóa trạng thái bí mật bằng giá trị ngẫu nhiên |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí |
|---|---|---|
| [1] | HMAC README (tính năng) | `hw/ip/hmac/README.md` |
| [2] | Theory of operation (kiến trúc, padding, HMAC) | `hw/ip/hmac/doc/theory_of_operation.md` |
| [3] | Bản đồ thanh ghi, trình tự lập trình, tín hiệu | `hw/ip/hmac/doc/registers.md`, `programmers_guide.md`, `interfaces.md` |
| [4] | Tài liệu online | https://opentitan.org/book/hw/ip/hmac/index.html |
| [5] | NIST FIPS 180-4, FIPS 198-1 | `docs/references/standards/` |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/opentitan (`hw/ip/hmac`, `hw/ip/prim/rtl/prim_sha2*`) |
| Commit | `0e1c0c6a1a6fb596832d490788db218b1d04ee09` (2026-12-10) |
| Ngày lấy về | 2026-12-11, sparse checkout, đã xóa `.git` lồng bên trong |
| Tác giả | lowRISC CIC, dự án OpenTitan |
| Giấy phép | Apache-2.0 |
| Trạng thái upstream | Đã tape-out trong chip Earl Grey 1.0.0; IP phiên bản 2.1.0, mức D2/V1 |
| Sửa đổi cục bộ | Không có. Thêm `prim_assert*.sv` (cùng commit) để tổng hợp được |

# Tổng quan

## Tính năng

Theo README của upstream:

- Hai chế độ: SHA-2 thuần, và HMAC dựa trên SHA-2.
- Digest SHA-2 256/384/512. Với `MultimodeEn = 1`, cả ba dùng chung một datapath 64 bit.
- Khóa HMAC tối đa 1024 bit; có thể sideload từ key manager (phần mềm không đọc được khóa).
- Lưu và khôi phục context để xen kẽ nhiều luồng message.
- FIFO message 32 × 32 bit, bus TL-UL; padding bằng phần cứng.
- Không chống tấn công kênh kề hay fault injection. Upstream ghi: *"It is meant purely for hashing acceleration."*

## Vị trí trong hệ thống gốc

Một IP ngoại vi trên bus TL-UL của chip Earl Grey. CPU Ibex ghi message vào FIFO qua thanh ghi, đọc digest qua thanh ghi `DIGEST_*`.

# Kiến trúc

## Block diagram

![HMAC IP: register module, HMAC core, SHA-2 engine (của upstream, hw/ip/hmac/doc/hmac_block_diagram.svg)](diagrams/hmac_block_diagram.png){width=90%}

![SHA-2 engine prim_sha2: message schedule, hàm nén, thanh ghi hash và digest 8×64 bit (của upstream, hw/ip/hmac/doc/sha2_block_diagram.svg)](diagrams/sha2_block_diagram.png){width=90%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `hmac` | `hw/ip/hmac/rtl/hmac.sv` | Top IP: thanh ghi, FIFO, ngắt |
| `hmac_core` | `hw/ip/hmac/rtl/hmac_core.sv` | FSM HMAC: `StIPad` → message → `StOPad` → digest trong cho mỗi message |
| `prim_sha2_pad` | `hw/ip/prim/rtl/prim_sha2_pad.sv` | Padding phần cứng |
| `prim_sha2` | `hw/ip/prim/rtl/prim_sha2.sv` | Engine nén SHA-2, 1 round/cycle |

# Giao tiếp

## Cổng tín hiệu (`prim_sha2`)

Đã đối chiếu với `hw/ip/prim/rtl/prim_sha2.sv`.

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk_i`, `rst_ni` | in | 1 | Clock, reset tích cực mức thấp |
| `wipe_secret_i`, `wipe_v_i` | in | 1, 32 | Xóa trạng thái bằng giá trị cho trước |
| `fifo_rvalid_i`, `fifo_rdata_i`, `fifo_rready_o` | in/in/out | 1, 64, 1 | Lấy từng word message từ FIFO |
| `sha_en_i` | in | 1 | Tắt thì xóa nội dung bên trong |
| `hash_start_i`, `hash_stop_i`, `hash_continue_i`, `hash_process_i` | in | 1 | Điều khiển một message |
| `digest_mode_i` | in | – | SHA2_256 / 384 / 512 |
| `message_length_i` | in | 64 | Độ dài message (bit) |
| `digest_i`, `digest_we_i`, `digest_o` | in/in/out | 8×64, 8, 8×64 | Nạp/đọc digest (lưu và khôi phục context) |
| `hash_done_o`, `hash_running_o`, `idle_o`, `digest_on_blk_o` | out | 1 | Trạng thái |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `MultimodeEn` | 0 | 1 = hỗ trợ SHA-384/512 (datapath 64 bit dùng chung) |

## Giao thức và timing

`hash_start_i` khởi động message; engine lấy 16 word từ FIFO, nén 64 round (SHA-256) và cộng digest. Trong lúc nén, engine **không** lấy thêm dữ liệu (đã đọc trong RTL: word chỉ được nạp vào cửa sổ khi `!run_hash`). Vì vậy mỗi block mất 16 + 64 + 1 = **81 cycle**; số này đã đo lại ở §8.

# Mô tả chức năng

- **1 round/cycle:** `round_q` tăng 1 mỗi cycle; 64 round cho SHA-256, 80 round cho SHA-384/512.
- **Nạp dữ liệu:** FSM `FifoLoadFromFifo` đẩy từng word vào cửa sổ `w` (`w_d = {shaf_rdata, w_q[15:1]}`), sau đó chờ ở `FifoWait` cho tới khi nén xong.
- **Multimode:** với SHA-256, word 32 bit được độn thành 64 bit (nửa trên bằng 0), vì datapath luôn rộng 64 bit.
- **HMAC:** `hmac_core` nén lại khối K⊕ipad và K⊕opad cho **mỗi** message (đã đọc FSM: đi qua `StIPad` và `StOPad` ở mỗi message).

# Số liệu upstream công bố

Không áp dụng: upstream không công bố LE/Fmax cho FPGA Cyclone. Số liệu ở §8 là do đồ án tự đo.

# Đo lại trong đồ án (cùng điều kiện)

**Điều kiện đo:** sv2v 0.0.13 chuyển SystemVerilog sang Verilog 2005 (Quartus Lite không đọc được toán tử streaming của OT) → Quartus Prime Lite 24.1 (Build 1077), EP4CE115F29C7, ràng buộc 100 MHz, mọi cổng là virtual pin, Fmax ở corner Slow 1200 mV 85°C. Số cycle/block đo bằng cocotb trên chính file sau sv2v (`hw/dv/ref/opentitan`, Verilator), digest đối chiếu `hashlib`.

| Thiết kế | Phạm vi | LE | Thanh ghi | Fmax (MHz) | Cycle/block | Mbit/s | Mbit/s / kLE |
|---|---|---|---|---|---|---|---|
| OT, MultimodeEn=0 | nén + padding + wipe | 3113 | 1120 | 78,89 | 81 | 499 | 160 |
| OT, MultimodeEn=1 | như trên, 256/384/512 | 6641 | 2208 | 70,02 | 81 (chế độ 256) | 443 | 67 |
| Đồ án, DoubleBuf=1 | nén + padding + AXIS + HMAC LOAD | 2995 | 2137 | 84,59 | 65 | 666 | 222 |
| Đồ án, DoubleBuf=0 | như trên, không bộ đệm ghép | 2465 | 1625 | 87,77 | 81 | 555 | 225 |

"OT" = `prim_sha2`, "Đồ án" = `sha256_engine`. Mbit/s = 512 / số cycle × Fmax. Nguồn: `results/syn_fpga/summary.csv` (kèm commit). Tái tạo: `make syn-fpga`.

> Cùng một RTL, Fmax còn phụ thuộc bộ chuyển đổi: OT qua yosys-slang đạt 85,5 MHz, qua sv2v đạt 78,9 MHz (đo ngày 2026-12-11). Vì vậy mọi thiết kế phải đi chung một quy trình; bảng trên là bản chính thức.

# So sánh với thiết kế của đồ án

| Tiêu chí | OpenTitan HMAC | Đồ án |
|---|---|---|
| CPU | Ibex | Ibex (`small`, D26) |
| Bus | TL-UL | AXI4 / AXI4-Stream / APB (D12) |
| Đường dữ liệu | CPU ghi từng word vào FIFO qua thanh ghi | AXI4-Stream từ MAC/DMA, băm on-the-fly; CPU không chạm vào dữ liệu (D8) |
| Song song | 1 engine | `NumCores` engine (FPGA 4, ASIC 2), chia frame thành đoạn 4 KB, Merkle 2 tầng (D27) |
| HMAC | Nén lại K⊕ipad / K⊕opad cho mỗi message | Keyring tính sẵn trạng thái ipad/opad (`InitLoad`): tiết kiệm 2 lần nén mỗi message |
| Thuật toán | SHA-256/384/512 | Chỉ SHA-256 (D15) |
| Bảo mật | wipe, sideload khóa | Dự kiến học theo wipe cho keyring |
| Diện tích / tốc độ (§8) | 3113 LE, 499 Mbit/s | DoubleBuf=1: **−4% LE, +34% Mbit/s**; DoubleBuf=0: **−21% LE, +11% Mbit/s** (cùng 81 cycle) |

# Kiểm chứng

- `hw/dv/ref/opentitan/test_ot_prim_sha2.py` (cocotb, Verilator) chạy trên file sau sv2v: digest khớp `hashlib`, đo được **81 cycle/block** ở cả `MultimodeEn` = 0 và 1 (chạy ngày 2026-12-11).
- Icarus bị treo (vòng lặp delta) với file sv2v của OT, nên testbench này dùng Verilator.

# Nhận xét và bài học áp dụng

- **Học được:**
  - xóa bí mật bằng giá trị ngẫu nhiên (`wipe_secret`), dùng cho HMAC keyring;
  - xử lý lỗi giao thức;
  - lưu và khôi phục context.
- **Đồ án làm khác, có số liệu cùng điều kiện:**
  - double buffer giảm số cycle từ 81 xuống 65;
  - chỉ làm SHA-256 để tránh datapath 64 bit. Theo §8, multimode tốn ×2,13 LE và giảm 58% Mbit/s/kLE, phù hợp với D15.
- **Không áp dụng:** bus TL-UL (D12); SHA-384/512 (D15), đưa vào mục "hướng phát triển" kèm số liệu ở §8.

# Phụ lục: tái tạo kết quả

```bash
source env.sh
make syn-fpga                                     # → results/syn_fpga/summary.csv
cd hw/dv/ref/opentitan && make MM=0 && make MM=1  # số cycle/block (cần chạy syn-fpga trước để có file sv2v)
```
