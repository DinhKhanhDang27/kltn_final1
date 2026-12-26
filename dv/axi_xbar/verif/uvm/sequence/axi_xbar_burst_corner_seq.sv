// File: axi_xbar_burst_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst 256 beat và đầu không thẳng hàng; đơn lẻ xen giữa vẫn OKAY.
class axi_xbar_burst_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_burst_corner_seq)
  function new(string name = "axi_xbar_burst_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [1:0] exp = cfg.BurstEn ? 0 : 2;
    wr_rd(0, 32'h1000, 255, exp);
    wr_rd(cfg.M - 1, ((cfg.S - 1) << 24) | 32'h2000, 255, exp);
    wr_rd(0, 32'h1003, 6, exp);
    wr_rd(0, 32'h3000);
    wr_rd(0, 32'h1FE0, 7, exp);
  endtask
endclass
