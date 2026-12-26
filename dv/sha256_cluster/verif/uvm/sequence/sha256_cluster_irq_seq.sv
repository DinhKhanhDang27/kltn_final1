// File: sha256_cluster_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt có kết quả và ngắt lỗi: mặt nạ, w1c, STATUS.
class sha256_cluster_irq_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_irq_seq)
  function new(string name = "sha256_cluster_irq_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    msg(rbytes(3), 1);
    clk_n(400);
    rd_chk(IRQ_STATUS, 1, "result available");
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "masked");
    rd_chk(STATUS, 0, "result FIFO not empty", 32'h1_0000);
    wr(IRQ_EN, 1);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "irq enabled");
    wr(IRQ_STATUS, 1);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "irq cleared");
    pop();
    wr(IRQ_EN, 2);
    sbx.expect_err(2, 2, 0, 1);
    raw_send(rbytes(1), 2, 2, 0, 1, 1);
    clk_n(400);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "error irq");
    flags(EKey);
    wr(IRQ_STATUS, 3);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "error irq cleared");
    pop();
  endtask
endclass
