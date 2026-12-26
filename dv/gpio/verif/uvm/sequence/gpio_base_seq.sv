// File: gpio_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: lái chân vào, chờ qua bộ đồng bộ.
class gpio_base_seq extends apb_base_seq;
  `uvm_object_utils(gpio_base_seq)
  gpio_env        env_h;
  gpio_config     cfg;
  gpio_scoreboard sbx;

  function new(string name = "gpio_base_seq");
    super.new(name);
  endfunction

  function void bind_env(gpio_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  task pins(bit [31:0] v, int unsigned n = 1);
    cfg.ctrl_vif.gin <= v;
    clk_n(n);
  endtask

  task pulse(bit [31:0] mask, int unsigned width, int unsigned gap = 6);
    pins(mask, width);
    pins(0, gap);
  endtask

  function bit [31:0] im();
    return sbx.imask;
  endfunction
endclass
