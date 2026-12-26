// File: axi_mem_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: một giao dịch đi qua mô hình, burst có thể khác INCR hoặc khác kích thước.
class axi_mem_base_seq extends axi_base_seq;
  `uvm_object_utils(axi_mem_base_seq)
  axi_mem_env        env_h;
  axi_mem_config     cfg;
  axi_mem_scoreboard sbx;

  function new(string name = "axi_mem_base_seq");
    super.new(name);
  endfunction

  function void bind_env(axi_mem_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    axi_sqr = e.axi_h.sqr;
    axi_vif = e.cfg.axi_vif;
    sb      = e.sb_h;
    if (cfg.HasInit) sbx.load_init("../../../../../../dv/axi_mem/init.hex");
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  task go(axi_item t);
    send(t);
    wait_done(t);
    if (t.write) sbx.chk_write(t);
    else sbx.chk_read(t);
  endtask

  task burst_wr(bit [31:0] addr, bit [7:0] len, bit rnd_strb = 0);
    axi_item t = mk(1, addr, len, rnd() & ((1 << cfg.IdWidth) - 1));
    if (rnd_strb) foreach (t.strb[i]) t.strb[i] = rnd();
    go(t);
  endtask

  task burst_rd(bit [31:0] addr, bit [7:0] len);
    go(mk(0, addr, len, rnd() & ((1 << cfg.IdWidth) - 1)));
  endtask

  // Ghi đầy trước khi đọc ngẫu nhiên: nội dung chưa ghi là không xác định (REQ-FUNC-007)
  task fill();
    for (int unsigned w = 0; w < cfg.DepthWords; w += 256)
      burst_wr(4 * w, (cfg.DepthWords - w < 256) ? cfg.DepthWords - w - 1 : 255);
  endtask

  task typed(bit w, bit [31:0] addr, bit [7:0] len, bit [1:0] burst, bit [2:0] size);
    axi_item t = mk(w, addr, len);
    t.burst = burst;
    t.size  = size;
    go(t);
  endtask

  task set_pct(int unsigned valid, int unsigned ready);
    env_h.axi_h.drv.valid_pct = valid;
    env_h.axi_h.drv.ready_pct = ready;
  endtask
endclass
