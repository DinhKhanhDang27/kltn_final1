// File: uart_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt RX watermark: có byte thì lên, đọc rồi xóa thì xuống.
class uart_irq_seq extends uart_base_seq;
  `uvm_object_utils(uart_irq_seq)
  function new(string name = "uart_irq_seq");
    super.new(name);
  endfunction

  task body();
    setup();
    wr(FIFO_CTRL, 1 << 2);
    wr(INTR_ENABLE, RxWm);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "no interrupt when empty");
    ser(8'h3C);
    #(bit_t);
    rd_chk(INTR_STATE, RxWm, "RX watermark", RxWm);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "interrupt raised");
    get(8'h3C);
    wr(INTR_STATE, RxWm);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "interrupt cleared");
  endtask
endclass
