# hw/vendor/riscv_dbg — mã vendor, KHÔNG SỬA

Mã nguồn mở của bên thứ ba dùng cho khối SYSDBG (D47, D53, D72). Giữ nguyên bản upstream, không chép vào `rtl/`.
Đặc tả, nguồn gốc và giấy phép: `docs/references/opensource/riscv_dbg/SPEC.md` (VND-RISCVDBG-001).

| Thư mục | Nguồn | Commit | Ngày lấy | Giấy phép | Phần giữ lại |
|---|---|---|---|---|---|
| `riscv_dbg/` | https://github.com/pulp-platform/riscv-dbg | `643607e19df3435cfd77cc56143e2637f5900a6e` (2026-09-15) | 2026-12-14 | Solderpad Hardware License 0.51 (`LICENSE`, `LICENSE.SiFive`) | `src/`, `debug_rom/`, `doc/` (3 file), README, CHANGELOG, `Bender.yml`, `src_files.yml` |
| `common_cells/` | https://github.com/pulp-platform/common_cells (tag v1.40.0) | `1281545696eb3fcba50ec5b4275993476a3c710e` (2026-07-02) | 2026-12-14 | Solderpad Hardware License 0.51 (`LICENSE`); `assertions.svh`: Apache-2.0 (lowRISC) | `src/fifo_v3.sv`, `include/common_cells/assertions.svh` |

Tên thư mục dùng gạch dưới (không `-`) để hợp lệ với mẫu đường dẫn của manifest (`util/ipgen/ip_schema.json`).
Không dùng `tech_cells_generic` (`dm_top` không cần).
