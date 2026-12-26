// File: axi_mem_unsupported_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// FIXED, WRAP và size khác 2: SLVERR, nhận đủ beat, bộ nhớ không đổi, giao dịch sau bình thường.
class axi_mem_unsupported_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_unsupported_corner_seq)
  function new(string name = "axi_mem_unsupported_corner_seq");
    super.new(name);
  endfunction

  task body();
    burst_wr(32'h80, 7);
    for (int w = 0; w < 2; w++) begin
      typed(w[0], 32'h80, 3, 0, 2);
      typed(w[0], 32'h80, 7, 2, 2);
      typed(w[0], 32'h80, 0, 1, 1);
      typed(w[0], 32'h80, 3, 1, 0);
    end
    burst_rd(32'h80, 7);
    burst_wr(32'h80, 7);
    burst_rd(32'h80, 7);
  endtask
endclass
