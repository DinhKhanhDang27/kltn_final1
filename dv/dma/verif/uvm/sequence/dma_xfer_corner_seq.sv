// File: dma_xfer_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Độ dài lẻ 1 tới 13 byte: tkeep dồn trái ở beat cuối; message dài không tròn word.
class dma_xfer_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_xfer_corner_seq)
  function new(string name = "dma_xfer_corner_seq");
    super.new(name);
  endfunction

  task body();
    for (int unsigned n = 1; n <= 13; n++) xfer(32'h800, n);
    xfer(32'h800, 1023);
  endtask
endclass
