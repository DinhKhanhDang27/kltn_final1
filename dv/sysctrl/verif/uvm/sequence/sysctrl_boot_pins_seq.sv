// File: sysctrl_boot_pins_seq.sv
// Tác giả: Phạm Chí Đạt
// Đặt pll_locked và boot_sel tĩnh, đọc lại qua thanh ghi.
class sysctrl_boot_pins_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_boot_pins_seq)
  function new(string name = "sysctrl_boot_pins_seq");
    super.new(name);
  endfunction

  task body();
    {cfg.ctrl_vif.pll, cfg.ctrl_vif.boot} <= 2'b11;
    clk_n(5);
    rd_chk(CLK_STATUS, 1, "PLL locked");
    rd_chk(BOOT_MODE, 1, "boot_sel high");
    {cfg.ctrl_vif.pll, cfg.ctrl_vif.boot} <= 2'b10;
    clk_n(5);
    rd_chk(CLK_STATUS, 1, "PLL still locked");
    rd_chk(BOOT_MODE, 0, "boot_sel low");
  endtask
endclass
