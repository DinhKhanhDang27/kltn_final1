// File: axi_mem_burst_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst 256 beat, burst vượt cuối bộ nhớ (DECERR phần ngoài), strobe ngẫu nhiên, đầu lệch.
class axi_mem_burst_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_burst_corner_seq)
  function new(string name = "axi_mem_burst_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] tail = 4 * (cfg.DepthWords - 4);
    burst_wr(0, 255);
    burst_rd(0, 255);
    if (tail[11:0] + 32 <= 4096) begin
      burst_wr(tail, 7);
      burst_rd(tail, 7);
    end
    burst_wr(32'h100, 31, 1);
    burst_rd(32'h100, 31);
    burst_wr(32'h183, 9);
    burst_rd(32'h180, 10);
    burst_rd(32'h182, 9);
  endtask
endclass
