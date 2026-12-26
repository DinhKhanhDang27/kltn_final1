// File: axi_xbar_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Kiểm định tuyến ở phía slave (vùng địa chỉ, ID master)
class axi_xbar_scoreboard extends dv_scoreboard;
  `uvm_component_utils(axi_xbar_scoreboard)
  axi_xbar_config cfg;
  uvm_analysis_imp #(axi_item, axi_xbar_scoreboard) addr_imp;
  int unsigned n_slv;  // giao dịch đã tới slave thật
  int unsigned grant[$];  // thứ tự master được cấp ở slave 0

  function new(string name, uvm_component parent);
    super.new(name, parent);
    addr_imp = new("addr_imp", this);
  endfunction

  function void write(axi_item t);
    int unsigned m = t.id >> cfg.IdWidth;
    n_slv++;
    chk(m < cfg.M, "master index in slave ID");
    chk(cfg.route(t.addr, t.len) < cfg.S, $sformatf("illegal access 0x%0h reached a slave", t.addr
        ));
    if (t.addr[31:24] == 0) grant.push_back(m);
  endfunction
endclass
