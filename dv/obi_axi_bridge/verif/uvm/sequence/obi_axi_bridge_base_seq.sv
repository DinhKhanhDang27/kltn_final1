// File: obi_axi_bridge_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: truy cập OBI và so dữ liệu, cờ lỗi.
class obi_axi_bridge_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(obi_axi_bridge_base_seq)
  obi_axi_bridge_env        env_h;
  obi_axi_bridge_config     cfg;
  obi_axi_bridge_scoreboard sbx;

  function new(string name = "obi_axi_bridge_base_seq");
    super.new(name);
  endfunction

  function void bind_env(obi_axi_bridge_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;
    obi   = e.obi_h;
    mem   = e.axi_h.drv;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  obi_driver obi;
  axi_slave_driver mem;

  task wr(bit [31:0] a, bit [31:0] d, bit [3:0] be = 4'hF, bit err = 0);
    bit [31:0] r;
    bit e;
    sbx.exp.push_back({1'b1, a});
    obi.access(1, a, d, be, r, e);
    sbx.chk_eq(e, err, $sformatf("err_o on write 0x%0h", a));
  endtask

  task rd(bit [31:0] a, bit [31:0] exp, bit err = 0);
    bit [31:0] r;
    bit e;
    sbx.exp.push_back({1'b0, a});
    obi.access(0, a, 0, 4'hF, r, e);
    sbx.chk_eq(e, err, $sformatf("err_o on read 0x%0h", a));
    if (!err) sbx.chk_eq(r, exp, $sformatf("rdata_o at 0x%0h", a));
  endtask

  task counts();
    clk_n(2);
    sbx.chk_eq(obi.n_rvalid, obi.n_gnt, "one rvalid per gnt");
  endtask
endclass
