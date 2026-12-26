// File: axi_xbar_parallel_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi master ghi đồng thời cùng một slave rồi slave riêng: dữ liệu hai master không lẫn.
class axi_xbar_parallel_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_parallel_corner_seq)
  function new(string name = "axi_xbar_parallel_corner_seq");
    super.new(name);
  endfunction

  task one_master(int m);
    bit [7:0] len = cfg.BurstEn ? 15 : 0;
    for (int i = 0; i < 6; i++) begin
      wr_rd(m, (m << 12) | (i << 6), len);
      wr_rd(m, ((m % cfg.S) << 24) | (m << 12) | 32'h800 | (i << 6), len);
    end
  endtask

  task body();
    all_masters();
  endtask
endclass
