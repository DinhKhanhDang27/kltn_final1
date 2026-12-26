// File: prim_arb_rr_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: một chu kỳ req/lock/ack và mặt nạ mọi bên.
class prim_arb_rr_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(prim_arb_rr_base_seq)
  prim_arb_rr_env        env_h;
  prim_arb_rr_config     cfg;
  prim_arb_rr_scoreboard sbx;

  function new(string name = "prim_arb_rr_base_seq");
    super.new(name);
  endfunction

  function void bind_env(prim_arb_rr_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;

  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  function bit [63:0] all_req();
    return (cfg.N == 64) ? '1 : (64'd1 << cfg.N) - 1;
  endfunction

  task cyc(bit [63:0] req, bit lock = 0, bit ack = 0, output prim_arb_rr_item t);
    t = prim_arb_rr_item::type_id::create("t");
    t.req = req;
    t.lock = lock;
    t.ack = ack;
    start_item(t, -1, env_h.agent_h.sqr);
    finish_item(t);
  endtask

  task idle();
    prim_arb_rr_item t;
    cyc(0, 0, 0, t);
  endtask
endclass
