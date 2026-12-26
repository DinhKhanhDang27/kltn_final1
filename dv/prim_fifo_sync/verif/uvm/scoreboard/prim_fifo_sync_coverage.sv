// File: prim_fifo_sync_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng: mức FIFO, ghi khi đầy, đọc khi rỗng, xóa cùng lúc ghi.
class prim_fifo_sync_coverage extends uvm_subscriber #(prim_fifo_sync_item);
  `uvm_component_utils(prim_fifo_sync_coverage)
  prim_fifo_sync_config cfg;
  int unsigned level;
  prim_fifo_sync_item t;
  covergroup cg;
    cp_level: coverpoint level {bins empty = {0}; bins partial = {1}; bins full = {2};}
    cp_wr: coverpoint t.wvalid;
    cp_rd: coverpoint t.rready;
    cp_clr: coverpoint t.clr;
    x_level_wr: cross cp_level, cp_wr;
    x_level_rd: cross cp_level, cp_rd;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void write(prim_fifo_sync_item t);
    this.t = t;
    level  = t.depth == 0 ? 0 : t.depth == cfg.Depth ? 2 : 1;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
