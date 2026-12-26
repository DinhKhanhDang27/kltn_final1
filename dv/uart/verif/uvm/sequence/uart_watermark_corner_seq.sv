// File: uart_watermark_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngưỡng TX và RX quét 0..17 và 31 ở mức FIFO cố định.
class uart_watermark_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_watermark_corner_seq)
  function new(string name = "uart_watermark_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned th[7] = '{0, 1, 4, 5, 16, 17, 31};
    setup(NcoFast, 0);
    repeat (4) put(8'h00, 0);
    repeat (4) ser(8'hFF);
    #(bit_t);
    lvl(4, 4);
    foreach (th[i]) begin
      wr(FIFO_CTRL, (th[i] << 7) | (th[i] << 2));
      wr(INTR_STATE, 32'h1F);
      rd_chk(INTR_STATE, 4 < th[i] ? TxWm : 0, $sformatf("TX watermark %0d", th[i]), TxWm);
      rd_chk(INTR_STATE, 4 >= th[i] ? RxWm : 0, $sformatf("RX watermark %0d", th[i]), RxWm);
    end
    wr(FIFO_CTRL, 32'h87);
  endtask
endclass
