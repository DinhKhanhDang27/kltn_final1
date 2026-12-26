// File: uart_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Sự kiện mức đặt lại khi điều kiện còn, sự kiện xung xóa được; mặt nạ từng nguồn.
class uart_irq_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_irq_corner_seq)
  function new(string name = "uart_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    setup();
    wr(FIFO_CTRL, (1 << 7) | (1 << 2));
    clk_n(2);
    wr(INTR_STATE, TxE | TxWm);
    rd_chk(INTR_STATE, TxE | TxWm, "level events stay", TxE | TxWm);
    ser(8'h01, 0);
    #(2 * bit_t);
    ser(8'h02);
    #(bit_t);
    for (int b = 0; b < 5; b++) begin
      wr(INTR_ENABLE, 1 << b);
      clk_n(1);
      sb.chk_eq(cfg.ctrl_vif.irq, b != 3, $sformatf("irq source %0d", b));
    end
    wr(INTR_STATE, 0);
    rd_chk(INTR_STATE, FErr, "write 0 keeps", FErr);
    wr(INTR_STATE, FErr);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "pulse event cleared");
    wr(INTR_ENABLE, RxWm);
    rd_chk(RDATA, 2, "read byte");
    wr(INTR_STATE, RxWm);
    rd_chk(INTR_STATE, 0, "level event clears after FIFO drains", RxWm);
    // tx_empty theo FIFO: đặt lại khi byte cuối còn trong bộ dịch
    setup(NcoFast, 0);
    put(8'h77);
    wr(INTR_STATE, TxE);
    rd_chk(INTR_STATE, 0, "FIFO holds one byte", TxE);
    setup(NcoFast, 1);
    clk_n(40);
    rd_chk(INTR_STATE, TxE, "tx_empty before frame ends", TxE);
    tx_drain();
  endtask
endclass
