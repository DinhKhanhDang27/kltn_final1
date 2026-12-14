// Danh sách file bổ sung để biên dịch top sysdbg cùng mã vendor (TẠM THỜI, chỉ dùng cho dv/run_dm_adhoc.py).
// Ghép sau hw/ip/sysdbg/sysdbg.f (sinh từ manifest). Khi ipgen/lint hỗ trợ mã vendor (SPEC TBD-001) thì chuyển
// các dòng này vào manifest và xóa file này. Đường dẫn tính từ gốc repo. Thứ tự: package trước.
+incdir+hw/vendor/riscv_dbg/common_cells/include
hw/vendor/riscv_dbg/riscv_dbg/src/dm_pkg.sv
hw/vendor/riscv_dbg/common_cells/src/fifo_v3.sv
hw/vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom.sv
hw/vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom_one_scratch.sv
hw/vendor/riscv_dbg/riscv_dbg/src/dm_csrs.sv
hw/vendor/riscv_dbg/riscv_dbg/src/dm_mem.sv
hw/vendor/riscv_dbg/riscv_dbg/src/dm_sba.sv
hw/vendor/riscv_dbg/riscv_dbg/src/dm_top.sv
hw/ip/sysdbg/rtl/sysdbg.sv
