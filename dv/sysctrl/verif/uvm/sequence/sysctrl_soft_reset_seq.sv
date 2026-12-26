// File: sysctrl_soft_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi khóa 0xA5 reset đúng một lần, cause sw.
class sysctrl_soft_reset_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_soft_reset_seq)
  function new(string name = "sysctrl_soft_reset_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wait_up();
    wr(RESET_CAUSE, 15);
    wr(SOFT_RESET, 32'hA5);
    measure_low(n);
    sb.chk_eq(n, cfg.ResetCycles + 2, "soft reset length");
    rd_chk(RESET_CAUSE, 4, "cause sw");
    clk_n(cfg.ResetCycles + 10);
    sb.chk_eq(cfg.ctrl_vif.rst_sys_n, 1, "one reset only");
  endtask
endclass
