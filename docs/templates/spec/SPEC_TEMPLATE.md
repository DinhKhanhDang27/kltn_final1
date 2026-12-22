---
# ====================================================================
# KHUNG ĐẶC TẢ CHUẨN — chép file này thành <tên>_spec.md (IP/hệ thống) hoặc SPEC.md (mã tham khảo, vendor) rồi điền.
# Trường để trống (xóa dòng) sẽ không hiện trên bìa.
# Sinh PDF: bash docs/templates/spec/build_pdf.sh «thư mục»/«tên»_spec.md
# ====================================================================
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã nguồn tham khảo"        # hoặc: "Đặc tả mã vendor", "Đặc tả khối thiết kế"
title: "«Tên IP»"
subtitle: "«Mô tả một dòng, ví dụ: Lõi SHA-256 Verilog, 1 round/cycle»"
doc_id: "REF-«TÊN»-001"                      # REF-* (tham khảo), VND-* (vendor), BLK-* (khối của đồ án)
version: "0.1"
date: "YYYY-MM-DD"
status: "Bản nháp"                           # Bản nháp / Đã review / Phát hành
author:
  - "«Người soạn»"
ip_name: "«tên module top / đường dẫn»"
source_url: "«https://github.com/...»"
commit: "«hash 40 ký tự»"
clone_date: "YYYY-MM-DD"
upstream_author: "«tác giả / tổ chức»"
license: "«SPDX, ví dụ BSD-2-Clause»"
diagram_origin: "«Của upstream (đường dẫn file) / Vẽ lại từ mã nguồn»"
revisions:
  - version: "0.1"
    date: "YYYY-MM-DD"
    author: "«Người soạn»"
    change: "Tạo tài liệu"
---

# Giới thiệu

## Mục đích

*Nêu tài liệu dùng để làm gì trong đồ án (ví dụ: đối chứng diện tích/tốc độ cho `sha256_core`, hoặc tham khảo kiến trúc HMAC).*

## Phạm vi

*Phần nào của mã nguồn được đặc tả. Phần nào không (ví dụ: chỉ lõi nén, không gồm giao tiếp bus).*

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| LE | Logic Element (Cyclone IV) |
| AXIS | AXI4-Stream |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí trong dự án |
|---|---|---|
| [1] | NIST FIPS 180-4, *Secure Hash Standard* | `docs/references/standards/` |
| [2] | *README / tài liệu của upstream* | *đường dẫn trong thư mục này* |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | *link* |
| Commit | *hash* (ngày commit) |
| Ngày lấy về | *YYYY-MM-DD*, đã xóa `.git` lồng bên trong |
| Tác giả | *...* |
| Giấy phép | *SPDX + file LICENSE* |
| Sửa đổi cục bộ | *Không có / liệt kê* |
| Phần được giữ lại | *Toàn bộ / liệt kê thư mục (nếu đã rút gọn)* |

> Mã tham khảo không được chép vào `rtl/` (quy tắc 3, CLAUDE.md). Muốn dùng phải có quyết định trong `notes/decisions.md` và đặt trong `vendor/`.

# Tổng quan

## Tính năng

- *Tính năng 1 (ví dụ: 1 round/cycle, 64 round cho mỗi block 512 bit)*
- *Tính năng 2*

## Vị trí trong hệ thống gốc

*IP này nằm ở đâu trong dự án upstream (ví dụ: một phần của IP HMAC trong OpenTitan Earl Grey).*

# Kiến trúc

## Block diagram

*Hình sinh từ `<tên>.dgm.yml` (cạnh spec) bằng `make diagrams` (khung: `docs/templates/diagram/diagram_template.dgm.yml`, ràng buộc: `docs/templates/diagram/STYLE.md`, D82); nhúng bản SVG với đúng `{width=NN%}` do công cụ in ra. Không vẽ tay.*

*Hình của upstream: dùng hình gốc và ghi nguồn. Hình vẽ lại: sinh bằng công cụ trên và ghi "vẽ lại".*

![*Chú thích hình: tên + nguồn (của upstream: đường dẫn file / vẽ lại từ mã nguồn)*](diagram_placeholder.svg){width=90%}

## Các khối con

| Khối | File | Chức năng |
|---|---|---|
| *sha256_core* | *src/rtl/sha256_core.v* | *Hàm nén, FSM điều khiển round* |
| *sha256_w_mem* | *src/rtl/sha256_w_mem.v* | *Message schedule* |

# Giao tiếp

## Cổng tín hiệu

| Tín hiệu | Hướng | Độ rộng | Mô tả |
|---|---|---|---|
| `clk` | in | 1 | Clock |
| `reset_n` | in | 1 | Reset tích cực mức thấp |
| *...* | | | |

## Tham số cấu hình

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| *MultimodeEn* | *0* | *Bật SHA-384/512* |

## Giao thức và timing

*Mô tả handshake (valid/ready, init/next...), thứ tự byte, số cycle từ lúc đưa block đến lúc có kết quả. Có thể chèn waveform (ảnh) hoặc đoạn mã.*

```text
cycle:   0    1 ... 64   65
init  : _/‾\_______________
ready : ‾\___________/‾‾‾‾
```

# Mô tả chức năng

*Luồng xử lý, FSM (bảng trạng thái hoặc hình), cách xử lý padding / nhiều block / reset giữa chừng.*

# Số liệu upstream công bố

| Chỉ số | Giá trị | Chip / tool / điều kiện | Nguồn |
|---|---|---|---|
| *LE* | *3882* | *Quartus II 13.1, EP4CE6 C6* | *README upstream* |

> Chỉ dùng để tham khảo. Không so sánh trực tiếp với số đo của đồ án vì khác chip, tool hoặc ràng buộc (quy tắc 4, CLAUDE.md).

# Đo lại trong đồ án (cùng điều kiện)

**Điều kiện đo:** *sv2v → Quartus Prime Lite 24.1, EP4CE22F17C6, ràng buộc 100 MHz, Fmax ở corner Slow 1200mV 85C; số cycle/block đo bằng cocotb, digest đối chiếu `hashlib`.*

| Thiết kế | LE | Thanh ghi | Fmax (MHz) | Cycle/block | Mbit/s | Mbit/s / kLE |
|---|---|---|---|---|---|---|
| *IP này* | | | | | | |

*Script và file kết quả: `fpga/de0-nano/synth_compare/run.sh`, `results.csv`.*

# So sánh với thiết kế của đồ án

| Tiêu chí | IP này | Đồ án |
|---|---|---|
| *Kiến trúc* | | |
| *Giao tiếp* | | |
| *Diện tích / tốc độ (cùng điều kiện)* | | |

# Kiểm chứng

*Testbench nào đã chạy với IP này, vector nào (NIST CAVP, RFC...), kết quả thật (số vector PASS/FAIL), cách chạy lại. Không ghi PASS nếu chưa chạy (quy tắc 5).*

# Nhận xét và bài học áp dụng

- *Điểm mạnh nên học (ví dụ: xóa bí mật sau khi dùng).*
- *Điểm không áp dụng và lý do (dẫn quyết định Dxx).*

# Phụ lục: tái tạo kết quả

```bash
source env.sh
bash fpga/de0-nano/synth_compare/run.sh
```
