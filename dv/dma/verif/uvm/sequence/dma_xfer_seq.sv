// File: dma_xfer_seq.sv
// Tác giả: Phạm Chí Đạt
// Chuyển 4, 64, 256 byte: dữ liệu, tuser, STATUS, BYTES_DONE.
class dma_xfer_seq extends dma_base_seq;
  `uvm_object_utils(dma_xfer_seq)
  function new(string name = "dma_xfer_seq");
    super.new(name);
  endfunction

  task body();
    xfer(32'h100, 4);
    xfer(32'h200, 64);
    xfer(32'h400, 256);
  endtask
endclass
