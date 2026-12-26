// File: sysctrl_boot_pins_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Chân pll_locked, boot_sel qua đúng 2 FF, hai chân độc lập, đổi liên tục.
class sysctrl_boot_pins_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_boot_pins_corner_seq)
  function new(string name = "sysctrl_boot_pins_corner_seq");
    super.new(name);
  endfunction

  task body();
    for (int v = 0; v < 4; v++) begin
      {cfg.ctrl_vif.pll, cfg.ctrl_vif.boot} <= 2'(v);
      clk_n(3);
      rd_chk(CLK_STATUS, v >> 1, "pll_locked");
      rd_chk(BOOT_MODE, v & 1, "boot_sel");
    end
    fork
      repeat (400) begin
        {cfg.ctrl_vif.pll, cfg.ctrl_vif.boot} <= 2'(rnd());
        clk_n(1);
      end
      repeat (60) begin
        bit [31:0] d;
        rd(rnd_pct(50) ? CLK_STATUS : BOOT_MODE, d);
      end
    join
  endtask
endclass
