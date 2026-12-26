// File: obi_axi_bridge_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Kiểm trường cố định của kênh địa chỉ AXI (một beat, 4 byte, INCR, ID, prot) và địa chỉ đúng yêu cầu OBI.
class obi_axi_bridge_scoreboard extends dv_scoreboard;
  `uvm_component_utils(obi_axi_bridge_scoreboard)
  obi_axi_bridge_config cfg;
  uvm_analysis_imp #(axi_item, obi_axi_bridge_scoreboard) addr_imp;
  bit [32:0] exp[$];  // {we, addr}

  function new(string name, uvm_component parent);
    super.new(name, parent);
    addr_imp = new("addr_imp", this);
  endfunction

  function void write(axi_item t);
    bit [32:0] e;
    chk_eq({t.len, t.size, t.burst}, {8'd0, 3'd2, 2'd1}, "single 4-byte INCR");
    chk_eq(t.id, cfg.AxiId, "AxID");
    chk_eq(t.prot, cfg.AxProt, "AxPROT");
    if (exp.size() == 0) chk(0, "unexpected AXI transaction");
    else begin
      e = exp.pop_front();
      chk_eq({t.write, t.addr}, e, "direction and address");
    end
  endfunction

  function void check_phase(uvm_phase phase);
    chk_eq(exp.size(), 0, "every request reached AXI");
  endfunction
endclass
