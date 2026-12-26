// File: uart_fifo_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Byte thứ 17 bị bỏ ở cả hai FIFO, rx_overflow; đọc FIFO rỗng trả 0.
class uart_fifo_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_fifo_corner_seq)
  function new(string name = "uart_fifo_corner_seq");
    super.new(name);
  endfunction

  task body();
    rd_chk(RDATA, 0, "empty RX read");
    setup(NcoFast, 0);
    for (int i = 0; i < 18; i++) put(8'h20 + 8'(i), i < 16);
    lvl(16, 0);
    for (int i = 0; i < 16; i++) ser(8'h40 + 8'(i));
    #(bit_t);
    rd_chk(INTR_STATE, 0, "no overflow at 16", Ovf);
    rd_chk(STATUS, 8, "RX full", 32'h18);
    repeat (2) ser(8'hEE);
    #(bit_t);
    rd_chk(INTR_STATE, Ovf, "overflow at 17", Ovf);
    for (int i = 0; i < 16; i++) rd_chk(RDATA, 8'h40 + i, "old bytes kept");
    rd_chk(RDATA, 0, "FIFO empty again");
    lvl(16, 0);
    setup(NcoFast, 1);
    tx_drain();
  endtask
endclass
