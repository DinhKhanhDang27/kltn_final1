---
project: "Secure Video Provenance SoC — RISC-V + SHA-256"
doc_type: "Đặc tả mã vendor"
title: "Ibex (lowRISC)"
subtitle: "CPU RISC-V 32 bit in-order, dùng làm CPU của SoC (cấu hình small, RV32IMC)"
doc_id: "VND-IBEX-001"
version: "1.0"
date: "2026-12-14"
status: "Đã review"
author:
  - "Claude (soạn), người dùng (duyệt)"
ip_name: "ibex_top (rtl/ibex_top.sv)"
source_url: "https://github.com/lowRISC/ibex"
commit: "741f02acd1a9dddf5d4ce04a7274b97a04b60264 (2026-12-11)"
clone_date: "2026-12-14 (rút gọn 51 MB → 8 MB)"
upstream_author: "lowRISC contributors (gốc: ETH Zürich / ĐH Bologna, PULP zero-riscy)"
license: "Apache-2.0 (LICENSE)"
diagram_origin: "Của upstream: doc/03_reference/images/blockdiagram.svg"
revisions:
  - version: "0.1"
    date: "2026-12-14"
    author: "Claude"
    change: "Thông tin vendor, phần được giữ lại, môi trường build (định dạng tự do)"
  - version: "1.0"
    date: "2026-12-14"
    author: "Claude"
    change: "Viết lại theo template chuẩn (D21); thêm cổng, cấu hình small (D26), cổng CHERIoT"
---

# Giới thiệu

## Mục đích

Ibex là CPU của SoC (D3). Tài liệu ghi nguồn gốc của mã vendor, những phần được giữ lại, cấu hình đã chọn và cách dùng trong đồ án: làm nền đo baseline phần mềm (D20) và sau này ghép vào SoC.

## Phạm vi

Gồm lõi `ibex_top` cùng các dependency (`vendor/lowrisc_ip`, `vendor/pulp_common_cells`) và môi trường mô phỏng Simple System. Không gồm DV của upstream (đã bỏ khi rút gọn).

## Thuật ngữ và viết tắt

| Viết tắt | Nghĩa |
|---|---|
| OBI | Giao thức bộ nhớ kiểu req/gnt/rvalid mà Ibex dùng |
| RVFI | RISC-V Formal Interface (cổng phục vụ kiểm chứng) |
| CHERIoT | Phần mở rộng bảo vệ bộ nhớ theo capability (bản Ibex này đã gộp vào) |

## Tài liệu tham khảo

| # | Tài liệu | Vị trí |
|---|---|---|
| [1] | Ibex documentation | https://ibex-core.readthedocs.io |
| [2] | Cấu hình có sẵn | `ibex_configs.yaml` |
| [3] | Simple System | `examples/simple_system/README.md` |

# Nguồn gốc và giấy phép

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/ibex |
| Commit | `741f02acd1a9dddf5d4ce04a7274b97a04b60264` (2026-12-11, Kulan Palanichamy) |
| Ngày lấy về | 2026-12-14 (`git clone --depth 1`), đã xóa `.git` lồng bên trong |
| Tác giả | lowRISC contributors |
| Giấy phép | Apache-2.0 |
| Quyết định | D3 (dùng Ibex), D20 (vendor + baseline trên Simple System), D26 (cấu hình `small`) |
| Sửa đổi cục bộ | **Không có.** Mọi thay đổi khi build (ví dụ `-Wno-fatal`) được làm trong `build/`, không sửa mã ở đây |
| Phần được giữ lại | Xem bên dưới; đã kiểm: build lại từ bản rút gọn cho kết quả giống hệt bản đầy đủ (NIST 81/81, 6355 cycle/block) |

- **Giữ:** `LICENSE`, `NOTICE`, `README.md`, `CREDITS.md`, `ibex_configs.yaml`, `src_files.yml`, `python-requirements.txt`, `*.core`; `rtl/`, `shared/`, `util/`, `lint/`, `dv/verilator/`; `examples/simple_system/`, `examples/sw/simple_system/`; `vendor/lowrisc_ip/`, `vendor/pulp_common_cells/`; `doc/03_reference/images/`.
- **Bỏ:** phần còn lại của `dv/` (UVM, riscv-dv), `formal/`, `syn/`, `ci/`, `nix/`, phần còn lại của `doc/` và `vendor/` (riscv-isa-sim, riscv-tests, riscv-arch-tests, google_riscv-dv, coremark). Muốn lấy lại thì clone đúng commit ở trên.

# Tổng quan

## Tính năng

- CPU RISC-V 32 bit, in-order, 2 tầng pipeline (IF, ID/EX), tùy chọn thêm tầng writeback.
- ISA: RV32I/E + M (bộ nhân Slow/Fast/SingleCycle) + C (Zca/Zcb/Zcmp) + B (None/Balanced/OTEarlGrey/Full) + Zicsr, Zifencei.
- Tùy chọn: PMP, debug, icache, SecureIbex, CHERIoT.

## Vị trí trong hệ thống gốc

Là CPU của OpenTitan Earl Grey (cấu hình `opentitan`) và nhiều SoC khác. Trong đồ án: CPU điều khiển của SoC; phần băm dữ liệu chạy trên bộ tăng tốc.

# Kiến trúc

## Block diagram

![Lõi Ibex (của upstream, doc/03_reference/images/blockdiagram.svg)](doc/03_reference/images/blockdiagram.svg){width=85%}

## Cấu hình dùng trong đồ án: `small` (D26)

| Tham số | Giá trị |
|---|---|
| `RV32M` | `RV32MFast` |
| `RV32B` | `RV32BNone` (không có Zbb) |
| `RV32ZC` | `RV32Zca` |
| `RegFile` | `RegFileFF` |
| `BranchTargetALU`, `WritebackStage`, `ICache`, `PMPEnable`, `SecureIbex` | 0 |

# Giao tiếp

## Cổng tín hiệu chính (`ibex_top`)

Đã đối chiếu với `rtl/ibex_top.sv`; liệt kê các nhóm SoC sẽ dùng.

| Nhóm | Tín hiệu | Ghi chú cho SoC |
|---|---|---|
| Clock/reset | `clk_i`, `rst_ni`, `test_en_i` | `test_en_i = 0` |
| Cấu hình | `hart_id_i`, `boot_addr_i` | `boot_addr_i = 0x0000_0000`, lệnh đầu tiên ở `+0x80` |
| Lệnh | `instr_req_o`, `instr_gnt_i`, `instr_rvalid_i`, `instr_addr_o`, `instr_rdata_i`, `instr_err_i` | Nối thẳng ROM/SRAM, không qua AXI (D28) |
| Dữ liệu | `data_req_o`, `data_gnt_i`, `data_rvalid_i`, `data_we_o`, `data_be_o`, `data_addr_o`, `data_wdata_o`, `data_rdata_i`, `data_err_i` | Qua bridge OBI→AXI, 1 yêu cầu chờ (D28) |
| Ngắt | `irq_software_i`, `irq_timer_i`, `irq_external_i`, `irq_fast_i[14:0]`, `irq_nm_i` | Từ CLINT/PLIC |
| Debug | `debug_req_i` | |
| CHERIoT | `cheriot_enable*_i`, `trvk_*`, `data_tag_*` | Không dùng: phải gán hằng theo hướng dẫn upstream (cần kiểm khi ghép SoC) |
| ECC/scramble | `*_intg_*`, `scramble_*` | Không dùng (`SecureIbex = 0`) |

## Tham số cấu hình

Xem bảng cấu hình `small` ở §4.2 và toàn bộ trong `ibex_configs.yaml`.

## Giao thức và timing

Cổng lệnh và cổng dữ liệu dùng req/gnt/rvalid. Theo RTL: prefetch buffer cho phép tối đa 2 yêu cầu chờ (`NUM_REQS = 2` trong `ibex_prefetch_buffer.sv`); LSU xử lý từng yêu cầu một (FSM `IDLE/WAIT_GNT/WAIT_RVALID…` trong `ibex_load_store_unit.sv`).

# Mô tả chức năng

Đọc tài liệu upstream [1]. Đồ án không sửa và không kiểm chứng lại logic bên trong Ibex; Ibex được dùng như một khối đã được kiểm chứng (D3).

# Số liệu upstream công bố

Không trích: số liệu diện tích/tốc độ của upstream đo trên công nghệ khác, không so sánh với đồ án (rule 4). Ibex là khối có sẵn, không phải đối tượng so sánh.

# Đo lại trong đồ án (cùng điều kiện)

**Baseline SHA-256 phần mềm (D20):** Simple System (bộ nhớ lý tưởng, 1 cycle), Verilator 5.054, GCC 15.2. Đo cycle/block của hàm nén bằng `mcycle`; nguồn: `results/sw/sha256_sw/summary.csv`.

| Cấu hình Ibex | -O2 | -O3 | -Os |
|---|---|---|---|
| `small` (dùng cho SoC) | 6355 | 5867 | 6544 |
| `small` + Zbb | 5135 | 4666 | 5301 |
| `maxperf` | 5900 | 5408 | 6056 |
| `maxperf` + Zbb | 4682 | 4207 | 4867 |

Với cấu hình `small` -O2, engine phần cứng (65 cycle/block) nhanh hơn **97,8×** khi chạy cùng clock. LE/Fmax của Ibex trên DE2-115 sẽ đo khi ghép SoC.

# So sánh với thiết kế của đồ án

Không áp dụng: Ibex là CPU, không có khối tương đương trong đồ án.

# Kiểm chứng

- Simple System chạy hello world và chương trình `sw/sha256_sw` (NIST CAVP 81/81, digest benchmark khớp `hashlib`) ở cả 4 cấu hình trong bảng §8.
- Build bằng `sw/ibex_ss/build_sim.sh`: FuseSoC 2.4.3, Verilator 5.054 (thêm `-Wno-fatal` vì phiên bản mới hơn bản Ibex kiểm thử), libelf và zlib lấy từ conda-forge.

# Nhận xét và bài học áp dụng

- Dùng `small` để tiết kiệm LE (D26). Baseline phần mềm vẫn đo cả Zbb để so sánh ba mức (D15).
- Bản Ibex này đã gộp CHERIoT: khi ghép SoC phải xác nhận cách gán hằng cho các cổng CHERIoT để chúng không ảnh hưởng tới hoạt động.
- Simple System có bộ nhớ lý tưởng, nên tỷ lệ tăng tốc là ước lượng thận trọng; sẽ đo lại trên SoC thật.

# Phụ lục: tái tạo kết quả

```bash
source env.sh
bash sw/ibex_ss/build_sim.sh small small     # mô phỏng Simple System, cấu hình small
bash sw/sha256_sw/run_bench.sh               # → results/sw/sha256_sw/summary.csv
```
