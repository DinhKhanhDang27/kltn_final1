// File: sha256_cluster_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Hai nguồn ngắt cùng chờ: mặt nạ từng nguồn, ghi 0 không xóa, xóa từng bit, kết quả mới đặt lại cờ.
class sha256_cluster_irq_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_irq_corner_seq)
  function new(string name = "sha256_cluster_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    msg(rbytes(0), 1);
    sbx.expect_err(2, 2, 0, 1);
    raw_send(rbytes(1), 2, 2, 0, 1, 1);
    clk_n(400);
    rd_chk(IRQ_STATUS, 3, "both sources pending");
    for (int e = 0; e < 4; e++) begin
      wr(IRQ_EN, e);
      clk_n(2);
      sb.chk_eq(cfg.ctrl_vif.irq, e != 0, $sformatf("IRQ_EN %0d", e));
    end
    wr(IRQ_STATUS, 0);
    rd_chk(IRQ_STATUS, 3, "write 0 keeps flags");
    wr(IRQ_STATUS, 1);
    rd_chk(IRQ_STATUS, 2, "clear one source");
    wr(IRQ_EN, 1);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "other source masked");
    flags(EKey);
    wr(IRQ_STATUS, 2);
    rd_chk(IRQ_STATUS, 0, "all cleared");
    pops(2);
    msg(rbytes(5), 3);
    clk_n(400);
    rd_chk(IRQ_STATUS, 1, "new result sets flag");
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "interrupt again");
    pop();
  endtask
endclass
