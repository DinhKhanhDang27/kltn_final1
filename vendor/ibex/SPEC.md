# Ibex (lowRISC) — mã vendor dùng trong đồ án

| Mục | Giá trị |
|---|---|
| Nguồn | https://github.com/lowRISC/ibex |
| Commit | `741f02acd1a9dddf5d4ce04a7274b97a04b60264` (2026-12-11, Kulan Palanichamy) |
| Ngày clone | 2026-12-14 (`git clone --depth 1`, đã xóa `.git` lồng bên trong; rút gọn từ 51 MB xuống 8 MB, xem bên dưới) |
| Tác giả | lowRISC contributors (ban đầu từ ETH Zürich / Đại học Bologna, dự án PULP "zero-riscy") |
| License | Apache License 2.0 (`LICENSE`) |
| Quyết định | D3 (dùng Ibex), D20 (vendor + Simple System làm nền đo baseline phần mềm) |
| Sửa đổi cục bộ | **Không có.** Mọi thay đổi khi build (ví dụ `-Wno-fatal`) được thực hiện trong thư mục `build/`, không sửa mã ở đây. |

## Phần được giữ lại (rút gọn 2026-12-14)
Chỉ giữ những gì Simple System và SoC cần. Đã kiểm: build lại từ bản rút gọn cho kết quả benchmark giống hệt bản đầy đủ (NIST 81/81, 6355 cycle/block).
- Gốc: `LICENSE`, `NOTICE`, `README.md`, `CREDITS.md`, `ibex_configs.yaml`, `src_files.yml`, `python-requirements.txt`, `*.core`
- `rtl/`, `shared/`, `util/`, `lint/`, `dv/verilator/` (bộ đếm hiệu năng của Simple System)
- `examples/simple_system/`, `examples/sw/simple_system/`
- `vendor/lowrisc_ip/` (các khối prim, simutil), `vendor/pulp_common_cells/` (+ file .core/.hjson tương ứng)
- `doc/03_reference/images/` (block diagram)
- **Đã bỏ:** `dv/` còn lại (UVM, riscv-dv), `formal/`, `syn/`, `ci/`, `nix/`, `doc/` còn lại, `vendor/` còn lại (riscv-isa-sim, riscv-tests, riscv-arch-tests, google_riscv-dv, coremark). Muốn lấy lại: clone đúng commit ở trên.

## Tóm tắt đặc tả
- CPU RISC-V 32 bit, in-order, 2 tầng pipeline (IF, ID/EX); tùy chọn thêm tầng writeback (3 tầng).
- ISA: RV32I/E + M (tùy chọn bộ nhân Slow/Fast/SingleCycle) + C (Zca/Zcb/Zcmp) + B (None/Balanced/OTEarlGrey/Full) + Zicsr, Zifencei; PMP, debug, icache, các tính năng bảo mật (SecureIbex) đều tùy chọn.
- Giao tiếp bộ nhớ: 2 cổng (lệnh, dữ liệu) theo giao thức req/gnt/rvalid (kiểu OBI) → đồ án cần bridge OBI→AXI (spec §4).
- Các cấu hình có sẵn trong `ibex_configs.yaml`: `small`, `opentitan`, `maxperf`, `maxperf-pmp-bmbalanced`...

## Block diagram (của upstream)
- `doc/03_reference/images/blockdiagram.svg` (toàn bộ lõi), `if_stage.svg`, `de_ex_stage.svg`.

## Dùng trong đồ án
- **Baseline SHA-256 phần mềm** (session 02): `examples/simple_system` (Ibex + RAM 1 MB + bộ đếm/timer + thiết bị in ra), mô phỏng bằng Verilator, dựng qua `sw/ibex_ss/build_sim.sh`.
  - Bộ nhớ của Simple System: cả cổng lệnh và cổng dữ liệu đều được grant ngay, rvalid sau 1 cycle (`ram_2p`, `INSTR_CYCLE_DELAY = 0`) → **bộ nhớ lý tưởng**, có lợi cho phần mềm. Tỷ lệ tăng tốc HW/SW tính trên nền này là ước lượng thận trọng (SoC thật có bus AXI và SDRAM sẽ làm phần mềm chậm hơn).
- **SoC** (sau này): lõi `ibex_top` trong `rtl/` + bridge OBI→AXI của đồ án.

## Môi trường build đã kiểm
- Verilator 5.054 (mới hơn bản Ibex kiểm thử → thêm `-Wno-fatal`: cảnh báo UNOPTPUBLIC/UNOPTFLAT), FuseSoC 2.4.3.
- libelf và zlib lấy từ conda-forge trong env `soc` (không cần sudo).
- GCC 15 (xPack `riscv-none-elf-gcc` 15.2) phải ghi rõ `_zicsr` trong `-march`.

## So sánh với thiết kế của đồ án
Ibex là CPU, không phải khối tương đương với khối nào của đồ án, nên không có bảng so sánh. Ibex được dùng như một khối có sẵn (D3).
