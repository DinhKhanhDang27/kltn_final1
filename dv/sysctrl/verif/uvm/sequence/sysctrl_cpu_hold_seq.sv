// File: sysctrl_cpu_hold_seq.sv
// Tác giả: Phạm Chí Đạt
// hold = 1 giữ CPU ở reset, hold = 0 nhả CPU, hệ thống không bị ảnh hưởng.
class sysctrl_cpu_hold_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_cpu_hold_seq)
  function new(string name = "sysctrl_cpu_hold_seq");
    super.new(name);
  endfunction

  task body();
    wait_up();
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 1, "CPU released by default");
    wr(CPU_CTRL, 1);
    clk_n(1);
    sb.chk_eq({cfg.ctrl_vif.rst_sys_n, cfg.ctrl_vif.rst_cpu_n}, 2'b10, "CPU held, system up");
    wr(CPU_CTRL, 0);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 1, "CPU released");
  endtask
endclass
