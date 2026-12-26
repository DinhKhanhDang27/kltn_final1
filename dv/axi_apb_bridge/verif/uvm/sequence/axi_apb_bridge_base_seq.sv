// File: axi_apb_bridge_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: gửi giao dịch và khai báo truy cập APB phải thấy.
class axi_apb_bridge_base_seq extends axi_base_seq;
  `uvm_object_utils(axi_apb_bridge_base_seq)
  axi_apb_bridge_env        env_h;
  axi_apb_bridge_config     cfg;
  axi_apb_bridge_scoreboard sbx;

  function new(string name = "axi_apb_bridge_base_seq");
    super.new(name);
  endfunction

  function void bind_env(axi_apb_bridge_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    axi_sqr = e.axi_h.sqr;
    axi_vif = e.cfg.axi_vif;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  function axi_item one(bit w, bit [31:0] addr, bit [7:0] len = 0);
    axi_item t = mk(w, addr, len, rnd() & ((1 << cfg.IdWidth) - 1));
    t.prot = rnd();
    return t;
  endfunction

  task start_t(axi_item t);
    sbx.expect_acc(t);
    send(t);
  endtask

  task go(axi_item t, bit [1:0] exp = 0);
    start_t(t);
    wait_done(t);
    sb.chk_eq(t.worst(), exp, $sformatf("response of 0x%0h", t.addr));
    if (!t.write) sb.chk_eq(t.data.size(), t.len + 1, "number of R beats");
  endtask

  task rd_exp(bit [31:0] addr, bit [31:0] exp, bit [1:0] resp = 0);
    axi_item t = one(0, addr);
    go(t, resp);
    sb.chk_eq(t.data[0], exp, "RDATA");
  endtask
endclass
