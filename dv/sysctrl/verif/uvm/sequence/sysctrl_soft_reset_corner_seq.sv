// File: sysctrl_soft_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Khóa sai một bit bị bỏ qua, bit cao bị bỏ qua, PSTRB thiếu bị từ chối.
class sysctrl_soft_reset_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_soft_reset_corner_seq)
  function new(string name = "sysctrl_soft_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wait_up();
    wr(RESET_CAUSE, 15);
    for (int b = 0; b < 8; b++) wr(SOFT_RESET, 32'hA5 ^ (1 << b));
    wr(SOFT_RESET, 32'hA500);
    wr(SOFT_RESET, 32'hA5, 4'b0001, 1);
    clk_n(5);
    sb.chk_eq(cfg.ctrl_vif.rst_sys_n, 1, "wrong keys do not reset");
    rd_chk(RESET_CAUSE, 0, "wrong keys set no cause");
    wr(SOFT_RESET, 32'hFFFF_FFA5);
    measure_low(n);
    sb.chk_eq(n, cfg.ResetCycles + 2, "upper bits ignored");
  endtask
endclass
