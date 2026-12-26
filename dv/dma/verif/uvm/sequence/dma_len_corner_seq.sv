// File: dma_len_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// LEN = 0: không AR, không AXIS, done và err lên, không ngắt; lần sau bình thường.
class dma_len_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_len_corner_seq)
  function new(string name = "dma_len_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_wr(INTR_ENABLE, 1);
    program_dma(32'h100, 0);
    axi_wr(CTRL, 1);
    wait_stop();
    clk_n(20);
    axi_rd_chk(STATUS, 6, "done and err");
    sb.chk_eq(sbx.n_ar, 0, "no read burst");
    sb.chk_eq(sink.n_beats, 0, "no AXIS beat");
    axi_rd_chk(INTR_STATE, 0, "no interrupt");
    xfer(32'h100, 20);
  endtask
endclass
