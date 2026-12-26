// File: prim_fifo_sync_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: một chu kỳ ghi/đọc/xóa của FIFO.
class prim_fifo_sync_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(prim_fifo_sync_base_seq)
  prim_fifo_sync_env        env_h;
  prim_fifo_sync_config     cfg;
  prim_fifo_sync_scoreboard sbx;

  function new(string name = "prim_fifo_sync_base_seq");
    super.new(name);
  endfunction

  function void bind_env(prim_fifo_sync_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;

  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  function bit [63:0] rdat();
    return {rnd(), rnd()} & ((64'd1 << cfg.Width) - 1);
  endfunction

  task cyc(bit wv = 0, bit [63:0] wd = 0, bit rr = 0, bit clr = 0, output prim_fifo_sync_item t);
    t = prim_fifo_sync_item::type_id::create("t");
    t.wvalid = wv;
    t.wdata = wd;
    t.rready = rr;
    t.clr = clr;
    start_item(t, -1, env_h.agent_h.sqr);
    finish_item(t);
  endtask

  task idle(int unsigned n = 1);
    prim_fifo_sync_item t;
    repeat (n) cyc(.t(t));
  endtask

  task fill(int unsigned n);
    prim_fifo_sync_item t;
    repeat (n) cyc(1, rdat(), 0, 0, t);
  endtask

  task drain(int unsigned n);
    prim_fifo_sync_item t;
    repeat (n) cyc(0, 0, 1, 0, t);
  endtask
endclass
