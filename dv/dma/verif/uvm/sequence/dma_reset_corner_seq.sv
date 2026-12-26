// File: dma_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa lúc chuyển: về rảnh, thanh ghi về 0, sau đó chuyển bình thường.
class dma_reset_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_reset_corner_seq)
  function new(string name = "dma_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    cfg.mem_vif.chk_en  = 0;
    cfg.axis_vif.chk_en = 0;
    void'(fill(32'h100, 512));
    program_dma(32'h100, 512);
    axi_wr(CTRL, 1);
    clk_n(30);
    cfg.ctrl_vif.do_reset(3);
    clk_n(3);
    sink.msgs.delete();
    cfg.mem_vif.chk_en  = 1;
    cfg.axis_vif.chk_en = 1;
    axi_rd_chk(STATUS, 0, "idle after reset");
    axi_rd_chk(SRC_ADDR, 0, "registers cleared");
    clk_n(50);
    sb.chk_eq(sink.msgs.size(), 0, "no stale AXIS data");
    xfer(32'h100, 100);
  endtask
endclass
