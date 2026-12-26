// File: dmi_axi_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Đếm và kiểm trường cố định của giao dịch AXI do SBA phát (một beat, 4 byte, INCR, ID 0, prot 0).
class dmi_axi_scoreboard extends dv_scoreboard;
  `uvm_component_utils(dmi_axi_scoreboard)
  dmi_axi_config cfg;
  uvm_analysis_imp #(axi_item, dmi_axi_scoreboard) addr_imp;
  int unsigned n_bus;
  bit [32:0] last;  // {write, addr}

  function new(string name, uvm_component parent);
    super.new(name, parent);
    addr_imp = new("addr_imp", this);
  endfunction

  function void write(axi_item t);
    n_bus++;
    last = {t.write, t.addr};
    chk_eq({t.len, t.size, t.burst, t.id, t.prot}, {8'd0, 3'd2, 2'd1, 12'd0, 3'd0},
           "fixed AXI fields");
  endfunction
endclass
