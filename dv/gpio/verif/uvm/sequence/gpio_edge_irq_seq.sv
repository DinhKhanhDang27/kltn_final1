// File: gpio_edge_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Sườn lên và sườn xuống đặt cờ theo mặt nạ, irq_o lên và xóa bằng w1c.
class gpio_edge_irq_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_edge_irq_seq)
  function new(string name = "gpio_edge_irq_seq");
    super.new(name);
  endfunction

  task body();
    wr(INTR_RISE_EN, 32'h0F);
    wr(INTR_FALL_EN, 32'h11);
    wr(INTR_EN, '1);
    pins('1, 5);
    rd_chk(INTR_STATUS, 32'h0F & im(), "rising edges");
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "irq on rising edge");
    wr(INTR_STATUS, '1);
    pins(0, 5);
    rd_chk(INTR_STATUS, 32'h11 & im(), "falling edges");
    wr(INTR_STATUS, 32'h01);
    rd_chk(INTR_STATUS, 32'h10 & im(), "clear one bit only");
    wr(INTR_STATUS, 32'h10);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "irq low after clear");
  endtask
endclass
