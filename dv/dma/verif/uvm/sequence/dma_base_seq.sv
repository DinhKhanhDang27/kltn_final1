// File: dma_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: nạp bộ nhớ, lập trình DMA, chờ xong, so message.
class dma_base_seq extends axi_base_seq;
  `uvm_object_utils(dma_base_seq)
  dma_env        env_h;
  dma_config     cfg;
  dma_scoreboard sbx;

  function new(string name = "dma_base_seq");
    super.new(name);
  endfunction

  function void bind_env(dma_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    axi_sqr = e.axi_h.sqr;
    axi_vif = e.cfg.axi_vif;
    sb      = e.sb_h;
    mem     = e.mem_h.drv;
    sink    = e.sink_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  typedef byte unsigned bytes_t[$];
  localparam bit [52:0] User = 53'h1_2345_6789_ABCD;
  axi_slave_driver mem;
  axis_sink sink;

  function bytes_t fill(bit [31:0] src, int unsigned n);
    bit [31:0] w;
    for (int unsigned i = 0; i < n; i++) begin
      if (i % 4 == 0) begin
        w = rnd();
        mem.poke(src + i, w);
      end
      fill.push_back(w[8*(i%4)+:8]);
    end
  endfunction

  task program_dma(bit [31:0] src, int unsigned n, bit [52:0] user = User);
    axi_wr(SRC_ADDR, src);
    axi_wr(LEN, n);
    axi_wr(TUSER_LO, user[31:0]);
    axi_wr(TUSER_HI, 32'(user[52:32]));
    sbx.new_msg(src);
  endtask

  task wait_stop(int unsigned max = 5000);
    bit [31:0] d;
    repeat (max) begin
      axi_rd(STATUS, d);
      if (d[1]) return;
    end
    sb.chk(0, "transfer did not finish");
  endtask

  function void chk_msg(bytes_t exp, bit [52:0] user = User);
    axis_item m;
    int unsigned bad = 0;
    sb.chk_eq(sink.msgs.size(), 1, "one message on AXIS");
    if (sink.msgs.size() == 0) return;
    m = sink.msgs.pop_front();
    sb.chk_eq(m.data.size(), exp.size(), "message length");
    foreach (exp[i]) if (i >= m.data.size() || m.data[i] != exp[i]) bad++;
    sb.chk_eq(bad, 0, "wrong bytes in message");
    sb.chk_eq(m.user, user, "tuser");
    sink.msgs.delete();
  endfunction

  // Một lần chuyển đầy đủ và mọi phép kiểm cuối
  task xfer(bit [31:0] src, int unsigned n, bit err = 0);
    bytes_t d = fill(src, n);
    program_dma(src, n);
    axi_wr(CTRL, 1);
    wait_stop();
    chk_msg(d);
    sb.chk_eq(sbx.n_beats, (n + 3) / 4, "read beats");
    axi_rd_chk(STATUS, err ? 6 : 2, "STATUS");
    axi_rd_chk(BYTES_DONE, n, "BYTES_DONE");
  endtask

  task apb_rw(bit w, bit [31:0] a, bit [31:0] wd, output bit [31:0] rd);
    apb_item t = apb_item::type_id::create("t");
    t.write = w;
    t.addr  = a;
    t.wdata = wd;
    start_item(t, -1, env_h.apb_h.sqr);
    finish_item(t);
    rd = t.rdata;
  endtask
endclass
