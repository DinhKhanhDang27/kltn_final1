// File: sysdbg_busy_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Quét khi giao dịch chưa xong: op 3 dính, lệnh mới bị bỏ, dmireset cho lấy kết quả.
class sysdbg_busy_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_busy_corner_seq)
  function new(string name = "sysdbg_busy_corner_seq");
    super.new(name);
  endfunction

  task body();
    env_h.dm_h.hold = 1;
    dmi(1, 4, 0, 0);
    dmi(0, 0, 0, 0);
    sbx.chk_eq(cap.op, 3, "read not finished");
    env_h.dm_h.hold = 0;
    clk_n(40);
    dmi_ignored(2, 2, 32'h99);
    sbx.chk_eq(cap.op, 3, "busy is sticky");
    dmistat(3);
    clear_err();
    dmi(0);
    sbx.chk_eq({cap.op, cap.addr, cap.data}, {2'd0, 7'd4, env_h.dm_h.mem[4]}, "result kept");
    env_h.dm_h.hold = 1;
    dmi(2, 8, 32'h11, 0);
    dmi_ignored(2, 9, 32'h22, 0);
    sbx.chk_eq(cap.op, 0, "write in flight is not an error");
    dmi(0, 0, 0, 0);
    sbx.chk_eq(cap.op, 3, "second write reported busy");
    env_h.dm_h.hold = 0;
    clk_n(40);
    clear_err();
    dmi_wr(9, 32'h22);
    dmi_rd_chk(9, 32'h22);
    dmi_rd_chk(8, 32'h11);
  endtask
endclass
