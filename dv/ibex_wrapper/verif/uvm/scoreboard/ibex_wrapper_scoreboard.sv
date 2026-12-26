// File: ibex_wrapper_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Kiểm yêu cầu AXI của Ibex: M0 chỉ đọc với AxProt 4, M1 AxProt 0; mỗi yêu cầu một beat 4 byte.
class ibex_wrapper_scoreboard extends dv_scoreboard;
  `uvm_component_utils(ibex_wrapper_scoreboard)
  ibex_wrapper_config cfg;
  uvm_analysis_imp #(axi_item, ibex_wrapper_scoreboard) addr_imp;
  int unsigned n_fetch;
  int unsigned n_data;
  bit [31:0] first_fetch;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    addr_imp = new("addr_imp", this);
  endfunction

  // Phân biệt hai master bằng prot: chỉ M0 được phát 4; monitor của M0 đặt id[11]
  function void write(axi_item t);
    bit m0 = t.id[11];
    chk_eq({t.len, t.size, t.burst, t.id[10:0]}, {8'd0, 3'd2, 2'd1, 11'd0},
           "one 4-byte INCR beat, ID 0");
    chk_eq(t.prot, m0 ? 4 : 0, m0 ? "M0 prot" : "M1 prot");
    if (m0) begin
      chk(!t.write, "M0 is read-only");
      if (n_fetch == 0) first_fetch = t.addr;
      n_fetch++;
    end else n_data++;
  endfunction
endclass
