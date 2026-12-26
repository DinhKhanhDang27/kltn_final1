// File: axi_mem_single_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Word đầu, word cuối, ngoài vùng một word, địa chỉ lệch.
class axi_mem_single_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_single_corner_seq)
  function new(string name = "axi_mem_single_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] last = 4 * (cfg.DepthWords - 1);
    burst_wr(0, 0);
    burst_wr(last, 0);
    burst_wr(last + 4, 0);
    burst_wr(32'h00FF_FFFC, 0);
    burst_rd(0, 0);
    burst_rd(last, 0);
    burst_rd(last + 4, 0);
    burst_rd(32'h00FF_FFFC, 0);
    for (int b = 1; b < 4; b++) begin
      burst_wr(32'h40 + b, 0);
      burst_rd(32'h40 + b, 0);
      burst_rd(32'h40, 0);
    end
  endtask
endclass
