// File: sysctrl_cpu_hold_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// hold sống qua reset hệ thống; nhả hold khi hệ thống đang reset; reset nguồn xóa hold.
class sysctrl_cpu_hold_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_cpu_hold_corner_seq)
  function new(string name = "sysctrl_cpu_hold_corner_seq");
    super.new(name);
  endfunction

  task body();
    wait_up();
    wr(CPU_CTRL, 1);
    src_pulse(1);
    clk_n(2);
    wait_up();
    clk_n(3);
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 0, "hold survives system reset");
    cfg.ctrl_vif.wdt <= 1;
    clk_n(2);
    wr(CPU_CTRL, 0);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 0, "CPU still in system reset");
    cfg.ctrl_vif.wdt <= 0;
    clk_n(2);
    wait_up();
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 1, "CPU follows system reset");
    wr(CPU_CTRL, 1);
    cfg.ctrl_vif.do_reset(2);
    clk_n(2);
    wait_up();
    sb.chk_eq(cfg.ctrl_vif.rst_cpu_n, 1, "power-on reset clears hold");
  endtask
endclass
