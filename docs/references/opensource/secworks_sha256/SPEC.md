---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"
title: "secworks/sha256"
subtitle: "Lõi SHA-224/256 Verilog 2001, 1 round/cycle, 66 cycle/block"
doc_id: "REF-SECWORKS-001"
version: "1.0"
date: "2026-12-14"
status: "Đã review"
author:
  - "Claude (soạn), người dùng (duyệt)"
ip_name: "sha256_core (src/rtl/sha256_core.v)"
source_url: "https://github.com/secworks/sha256"
commit: "ccb3c08a2e268dfffd14d0a9f3fc55bf36de2b48 (2026-12-09)"
clone_date: "2026-12-11"
upstream_author: "Joachim Strömbergson (Assured Security Consultants)"
license: "BSD-2-Clause (LICENSE)"
diagram_origin: "Vẽ lại từ mã nguồn (upstream không có tài liệu kiến trúc)"
revisions:
  - version: "0.1"
    date: "2026-12-11"
    author: "Claude"
    change: "Tóm tắt đặc tả, số liệu upstream, so sánh lõi (định dạng tự do)"
  - version: "1.0"
    date: "2026-12-14"
    author: "Claude"
    change: "Viết lại theo template chuẩn (D21); block diagram SVG vẽ lại; số đo lại sau D18/D22"
---

# Giới thiệu

## Mục đích

Đối chứng diện tích và tốc độ cho lõi nén `sha256_core` của đồ án, đo trên **cùng chip, cùng tool, cùng ràng buộc** (CLAUDE.md, rule 4). secworks là lõi SHA-256 mã nguồn mở được trích dẫn nhiều. Đồ án chỉ dùng nó để so sánh, **không** đưa vào `hw/ip/` (rule 3).

## Phạm vi

Đặc tả lõi nén `sha256_core` cùng hai khối con `sha256_w_mem` và `sha256_k_constants`. Wrapper có padding (`sha256_core_with_final_padding`) chỉ được tổng hợp để lấy LE/Fmax; chưa đo được số cycle (xem §10).

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| LE | Logic Element (Cyclone IV) |
| FSM | Máy trạng thái hữu hạn |
| IV | Giá trị khởi tạo H(0) (FIPS 180-4 §5.3.3) |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí |
|---|---|---|
| [1] | NIST FIPS 180-4, *Secure Hash Standard* | `docs/references/standards/NIST.FIPS.180-4.pdf` |
| [2] | README của upstream (số liệu tổng hợp) | `README.md` (thư mục này) |
| [3] | Mã nguồn lõi | `src/rtl/sha256_core.v`, `sha256_w_mem.v`, `sha256_k_constants.v` |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/secworks/sha256 |
| Commit | `ccb3c08a2e268dfffd14d0a9f3fc55bf36de2b48` (2026-12-09) |
| Ngày lấy về | 2026-12-11, đã xóa `.git` lồng bên trong |
| Tác giả | Joachim Strömbergson (Assured Security Consultants) |
| Giấy phép | BSD-2-Clause: được dùng và trích dẫn, phải giữ thông báo bản quyền |
| Sửa đổi cục bộ | Không có |
| Phần được giữ lại | Toàn bộ repo upstream |

> Mã tham khảo không được chép vào `hw/ip/` (rule 3, CLAUDE.md). Upstream không có tài liệu riêng (thư mục `doc` ghi "currently not done"), nên thông tin ở đây lấy từ `README.md` và mã nguồn.

# Tổng quan

## Tính năng

- SHA-256 và SHA-224 (chọn bằng `mode`), theo FIPS 180-4.
- 1 round/cycle, **66 cycle/block** (64 round + 1 cycle khởi tạo + 1 cycle cộng H), đo lại ở §8.
- Điều khiển bằng xung `init` (block đầu, dùng IV) và `next` (block tiếp theo).
- Message schedule: 16 thanh ghi 32 bit + mạch mở rộng W[t] (`sha256_w_mem`).
- Lõi **không** có padding; wrapper `sha256_core_with_final_padding` thêm padding phần cứng.

## Vị trí trong hệ thống gốc

Lõi nằm trong các wrapper: `sha256.v` (giao tiếp thanh ghi 32 bit), `src/interfaces/stream` (giao tiếp stream, không padding), `src/interfaces/axi4` (AXI4-Lite, upstream ghi là đang phát triển).

# Kiến trúc

## Block diagram

![sha256_core của secworks — vẽ lại từ src/rtl/sha256_core.v, sha256_w_mem.v, sha256_k_constants.v](diagrams/sha256_core_redrawn.svg){width=95%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| `sha256_core` | `src/rtl/sha256_core.v` | FSM `CTRL_IDLE → CTRL_ROUNDS → CTRL_DONE`, bộ đếm `t_ctr`, biến a..h, thanh ghi H0..H7 |
| `sha256_w_mem` | `src/rtl/sha256_w_mem.v` | Message schedule: 16 thanh ghi + mở rộng W[t] |
| `sha256_k_constants` | `src/rtl/sha256_k_constants.v` | ROM hằng số K[t] (FIPS 180-4 §4.2.2) |
| `sha256_final_padding` | `src/rtl/sha256_final_padding.v` | Padding phần cứng (dùng trong wrapper có padding) |

# Giao tiếp

## Cổng tín hiệu

Đã đối chiếu với `src/rtl/sha256_core.v`.

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk` | in | 1 | Clock |
| `reset_n` | in | 1 | Reset tích cực mức thấp |
| `init` | in | 1 | Xung: bắt đầu message mới bằng block hiện tại (dùng IV) |
| `next` | in | 1 | Xung: xử lý block tiếp theo của message |
| `mode` | in | 1 | 1 = SHA-256, 0 = SHA-224 |
| `block` | in | 512 | Block đã padding |
| `ready` | out | 1 | Lõi rảnh, nhận được `init`/`next` |
| `digest` | out | 256 | Kết quả |
| `digest_valid` | out | 1 | `digest` hợp lệ |

## Tham số cấu hình

Không áp dụng: lõi không có tham số Verilog.

## Giao thức và timing

Đặt `block`, phát xung `init` (block đầu) hoặc `next` (block sau) khi `ready = 1`. Sau 66 cycle, `digest_valid = 1` và `ready = 1`. Bên điều khiển phải tự giữ dữ liệu và chờ `ready`; lõi không có handshake valid/ready.

# Mô tả chức năng

FSM 3 trạng thái. Ở `CTRL_IDLE`, xung `init`/`next` nạp a..h (từ IV hoặc H hiện tại) và nạp block vào `sha256_w_mem`. `CTRL_ROUNDS` chạy 64 round, mỗi cycle một round. `CTRL_DONE` cộng a..h vào H, bật `digest_valid` và quay về `CTRL_IDLE`. Không nhận block mới trong lúc đang nén.

# Số liệu upstream công bố

| Chỉ số | Giá trị | Chip / tool / điều kiện | Nguồn |
|---|---|---|---|
| LE / register / Fmax | 3882 LE, 1813 reg, 74 MHz | Cyclone IV E EP4CE6F17C6, Quartus II 13.1 | README |
| LE / Fmax | 3773 LE, 76 MHz | Cyclone IV GX EP4CGX22CF19C6 | README |
| ALM / Fmax | 1469 ALM, 79 MHz | Cyclone V | README |
| LUT / Fmax | 2471 LUT, 108 MHz | Artix-7 xc7a200t-3, ISE 14.7 | README |
| Diện tích / Fmax | 14 200 µm², 250 MHz | ASIC 40 nm low-power | README |
| Chu kỳ clock | `CLOCK_PERIOD` 25,9 ns | SKY130 qua LibreLane | `data/sky130.yaml` |

> Chỉ dùng để tham khảo. Không so sánh trực tiếp với số đo của đồ án vì khác chip, tool hoặc ràng buộc (rule 4, CLAUDE.md). Ví dụ: README ghi 3882 LE / 74 MHz trên EP4CE6 C6 với Quartus II 13.1, còn khi đo lại trên EP4CE115 C7 với Quartus Lite 24.1 thì được 2357 LE / 66,5 MHz.

# Đo lại trong đồ án (cùng điều kiện)

**Điều kiện đo:** Quartus Prime Lite 24.1 (Build 1077), EP4CE115F29C7, ràng buộc 100 MHz, mọi cổng là virtual pin, Fmax ở corner Slow 1200 mV 85°C. secworks là Verilog 2001 nên Quartus đọc trực tiếp; mã của đồ án đi qua sv2v 0.0.13. Số cycle/block đo bằng cocotb, digest đối chiếu `hashlib`.

| Thiết kế | LE | Thanh ghi | Fmax (MHz) | Cycle/block | Mbit/s | Mbit/s / kLE |
|---|---|---|---|---|---|---|
| secworks, lõi | 2357 | 1034 | 66,46 | 66 | 516 | 219 |
| secworks, có padding | 3248 | 1616 | 67,44 | chưa đo được | – | – |
| Đồ án, lõi | 2255 | 1033 | 84,56 | 65 | 666 | 295 |

"Lõi" = `sha256_core`; "có padding" = `sha256_core_with_final_padding`. Mbit/s = 512 / số cycle × Fmax. Nguồn: `results/syn_fpga/summary.csv` (kèm commit), số cycle từ `hw/dv/ref/secworks` (secworks) và `hw/ip/sha256/dv`, bench core (đồ án). Tái tạo: `make syn-fpga`.

# So sánh với thiết kế của đồ án

| Tiêu chí | secworks | Đồ án (`hw/ip/sha256`, khối `sha256_core`) |
|---|---|---|
| Cycle/block | 66 | **65**: cycle cộng H gộp với cycle nhận block kế tiếp |
| Giao tiếp | Xung `init`/`next` + `ready` | valid/ready + chế độ khởi tạo `init_e` |
| Nạp trạng thái ngoài (HMAC tính sẵn ipad/opad) | Không | Có (`InitLoad`) |
| Message schedule | `sha256_w_mem`: 16 thanh ghi + mở rộng | Cửa sổ trượt 16 word (cùng ý tưởng) |
| Nạp từng word (bỏ bộ đệm ghép) | Không | Có (`LoadWords`, dùng cho engine `DoubleBuf = 0`) |
| SHA-224 | Có | Không (D15) |
| Diện tích / tốc độ (cùng điều kiện, §8) | 2357 LE, 516 Mbit/s | **2255 LE (−4%), 666 Mbit/s (+29%)** |

# Kiểm chứng

- `hw/dv/ref/secworks/test_secworks.py` (cocotb, Icarus): băm message 4 và 20 block liên tục. Digest khớp `hashlib`, đo được **66,0 cycle/block**. Chạy lại ngày 2026-12-14 sau khi chuyển thư mục: 1/1 PASS.
- Wrapper `sha256_core_with_final_padding`: driver của đồ án cho digest sai với message từ 1 block đầy đủ trở lên. Chưa rõ nguyên nhân (có thể do driver hiểu sai giao thức của wrapper), nên **chưa có số cycle/block** và wrapper này không được đưa vào bảng thông lượng.

# Nhận xét và bài học áp dụng

- **Học được:** cấu trúc rõ ràng, tách `w_mem` và `k_constants`, mô hình Python đi kèm (`src/model/sha256.py`).
- **Đồ án làm khác:**
  - bỏ cycle khởi tạo riêng để còn 65 cycle;
  - dùng valid/ready thay cho xung `init`/`next`, để ghép được với AXIS;
  - thêm `InitLoad` cho HMAC tính sẵn.
- **Không áp dụng:** SHA-224 (D15).
- **Tham khảo cho bước sau:** `data/sky130.yaml` là cấu hình LibreLane cho SKY130, hữu ích khi chạy OpenLane2 (giai đoạn physical design).

# Phụ lục: tái tạo kết quả

```bash
source env.sh
make syn-fpga                                   # tổng hợp cùng điều kiện → results/syn_fpga/summary.csv
cd hw/dv/ref/secworks && make SIM_BUILD=../../../../build/ref_secworks   # số cycle/block
```
