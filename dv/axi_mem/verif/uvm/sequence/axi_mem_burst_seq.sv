// File: axi_mem_burst_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst INCR 2, 4, 16, 64 beat ghi rồi đọc lại.
class axi_mem_burst_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_burst_seq)
  function new(string name = "axi_mem_burst_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned len[4] = '{1, 3, 15, 63};
    foreach (len[i]) begin
      burst_wr(32'h200, len[i]);
      burst_rd(32'h200, len[i]);
    end
  endtask
endclass
