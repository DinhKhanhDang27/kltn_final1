// File: dma_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt khi chuyển xong theo INTR_ENABLE, xóa bằng w1c.
class dma_irq_seq extends dma_base_seq;
  `uvm_object_utils(dma_irq_seq)
  function new(string name = "dma_irq_seq");
    super.new(name);
  endfunction

  task body();
    xfer(32'h100, 32);
    axi_rd_chk(INTR_STATE, 1, "state set");
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "masked");
    axi_wr(INTR_ENABLE, 1);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "irq when enabled");
    axi_wr(INTR_STATE, 0);
    axi_rd_chk(INTR_STATE, 1, "write 0 keeps");
    axi_wr(INTR_STATE, 1);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "cleared");
    xfer(32'h200, 8);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "irq again after next transfer");
  endtask
endclass
