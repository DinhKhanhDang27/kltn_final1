// File: axi_xbar_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: phát giao dịch từ master m, ghi rồi đọc lại, chạy mọi master song song.
class axi_xbar_base_seq extends axi_base_seq;
  `uvm_object_utils(axi_xbar_base_seq)
  axi_xbar_env        env_h;
  axi_xbar_config     cfg;
  axi_xbar_scoreboard sbx;

  function new(string name = "axi_xbar_base_seq");
    super.new(name);
  endfunction

  function void bind_env(axi_xbar_env e);
    env_h = e;
    cfg = e.cfg;
    sbx = e.sb_h;
    sb = e.sb_h;
    axi_vif = e.mst_h[0].mon.vif;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  function bit [11:0] rid();
    return rnd() & ((1 << cfg.IdWidth) - 1);
  endfunction

  task start_t(int m, axi_item t);
    send(t, env_h.mst_h[m].sqr);
  endtask

  task fin(axi_item t, bit [1:0] exp);
    wait_done(t, 20000);
    sb.chk_eq(t.worst(), exp, $sformatf("response of 0x%0h len %0d", t.addr, t.len));
    if (!t.write) sb.chk_eq(t.data.size(), t.len + 1, "number of R beats");
  endtask

  // Ghi rồi đọc lại; exp khác 0 thì dữ liệu đọc phải bằng 0
  task wr_rd(int m, bit [31:0] addr, bit [7:0] len = 0, bit [1:0] exp = 0);
    axi_item w = mk(1, addr, len, rid()), r = mk(0, addr, len, rid());
    start_t(m, w);
    fin(w, exp);
    start_t(m, r);
    fin(r, exp);
    foreach (r.data[i])
      sb.chk_eq(r.data[i], exp ? 0 : w.data[i], $sformatf("beat %0d of 0x%0h", i, addr));
  endtask

  task rates(int unsigned pct);
    foreach (env_h.mst_h[i]) begin
      env_h.mst_h[i].drv.valid_pct = pct;
      env_h.mst_h[i].drv.ready_pct = pct;
    end
    foreach (env_h.slv_h[i]) begin
      env_h.slv_h[i].drv.valid_pct = pct;
      env_h.slv_h[i].drv.ready_pct = pct;
    end
  endtask

  // Luồng của một master trong test song song; sequence con ghi đè
  virtual task one_master(int m);
  endtask

  task all_masters();
    for (int i = 0; i < cfg.M; i++) begin
      automatic int m = i;
      fork
        one_master(m);
      join_none
    end
    wait fork;
  endtask
endclass
