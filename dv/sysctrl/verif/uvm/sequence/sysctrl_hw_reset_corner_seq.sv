// File: sysctrl_hw_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nguồn giữ lâu, nguồn thứ hai chồng lên, nhiễu giữa hai sườn clock bị bỏ qua.
class sysctrl_hw_reset_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_hw_reset_corner_seq)
  function new(string name = "sysctrl_hw_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n, r = cfg.ResetCycles + 2;
    wait_up();
    fork
      src_pulse(0, 7);
      measure_low(n);
    join
    sb.chk_eq(n, 6 + r, "held source extends reset");
    for (int unsigned d = 1; d <= r; d += (r > 40 ? 32 : 1)) begin
      clk_n(4);
      fork
        begin
          src_pulse(0);
          clk_n(d - 1);
          src_pulse(1);
        end
        measure_low(n);
      join
      sb.chk_eq(n, d + r, $sformatf("second source after %0d clocks", d));
    end
    wr(RESET_CAUSE, 15);
    @(posedge cfg.ctrl_vif.clk);
    #3ns cfg.ctrl_vif.wdt = 1;
    cfg.ctrl_vif.ndm = 1;
    #5ns cfg.ctrl_vif.wdt = 0;
    cfg.ctrl_vif.ndm = 0;
    clk_n(5);
    sb.chk_eq(cfg.ctrl_vif.rst_sys_n, 1, "glitch between edges ignored");
    rd_chk(RESET_CAUSE, 0, "no cause from glitch");
  endtask
endclass
