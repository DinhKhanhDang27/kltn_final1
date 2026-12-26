// File: intmap_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: đặt mức nguồn ngắt.
class intmap_base_seq extends apb_base_seq;
  `uvm_object_utils(intmap_base_seq)
  intmap_env        env_h;
  intmap_config     cfg;
  intmap_scoreboard sbx;

  function new(string name = "intmap_base_seq");
    super.new(name);
  endfunction

  function void bind_env(intmap_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  task set_irq(bit [14:0] v);
    cfg.ctrl_vif.irq <= v;
    clk_n(1);
  endtask
endclass
