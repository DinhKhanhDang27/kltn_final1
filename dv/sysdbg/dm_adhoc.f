// Danh sách file bổ sung để biên dịch top sysdbg cùng mã vendor (TẠM THỜI, chỉ dùng cho dv/run_dm_adhoc.py).
// Ghép sau rtl/sysdbg/sysdbg.f (sinh từ manifest). Khi ipgen/lint hỗ trợ mã vendor (SPEC TBD-001) thì chuyển
// các dòng này vào manifest và xóa file này. Đường dẫn tính từ gốc repo. Thứ tự: package trước.
+incdir+vendor/riscv_dbg/common_cells/include
vendor/riscv_dbg/riscv_dbg/src/dm_pkg.sv
vendor/riscv_dbg/common_cells/src/fifo_v3.sv
vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom.sv
vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom_one_scratch.sv
vendor/riscv_dbg/riscv_dbg/src/dm_csrs.sv
vendor/riscv_dbg/riscv_dbg/src/dm_mem.sv
vendor/riscv_dbg/riscv_dbg/src/dm_sba.sv
vendor/riscv_dbg/riscv_dbg/src/dm_top.sv
rtl/sysdbg/sysdbg.sv
