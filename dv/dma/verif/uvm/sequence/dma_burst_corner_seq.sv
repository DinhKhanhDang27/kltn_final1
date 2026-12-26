// File: dma_burst_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Message cắt ngang biên 4 KB, bắt đầu sát biên, dài hơn 4 KB.
class dma_burst_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_burst_corner_seq)
  function new(string name = "dma_burst_corner_seq");
    super.new(name);
  endfunction

  task body();
    xfer(32'h1F80, 600);
    xfer(32'h2FFC, 13);
    xfer(32'h3FF0, 4103);
    xfer(32'h5000, 1024);
  endtask
endclass
