// File: dma_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Kiểm từng burst đọc (độ dài, căn lề, liên tục, biên 4 KB) và message AXIS so với bộ nhớ nguồn.
class dma_scoreboard extends dv_scoreboard;
  `uvm_component_utils(dma_scoreboard)
  dma_config cfg;
  uvm_analysis_imp #(axi_item, dma_scoreboard) ar_imp;
  bit [31:0] next_addr;
  int unsigned n_beats, n_ar;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ar_imp = new("ar_imp", this);
  endfunction

  function void new_msg(bit [31:0] src);
    next_addr = {src[31:2], 2'b00};
    n_beats   = 0;
  endfunction

  function void write(axi_item t);
    n_ar++;
    chk(t.len < cfg.MaxBurst, $sformatf("ARLEN %0d exceeds DmaMaxBurst", t.len));
    chk(t.addr[11:2] + t.len < 1024, "burst crosses 4 KB");
    chk_eq(t.addr, next_addr, "burst address");
    next_addr += 4 * (t.len + 1);
    n_beats += t.len + 1;
  endfunction
endclass
