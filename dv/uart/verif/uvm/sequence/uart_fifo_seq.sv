// File: uart_fifo_seq.sv
// Tác giả: Phạm Chí Đạt
// Mức FIFO, cờ đầy/rỗng, xóa riêng từng FIFO.
class uart_fifo_seq extends uart_base_seq;
  `uvm_object_utils(uart_fifo_seq)
  function new(string name = "uart_fifo_seq");
    super.new(name);
  endfunction

  task body();
    setup(NcoFast, 0);
    for (int i = 1; i <= 16; i++) begin
      put(8'(i), 0);
      lvl(i, 0);
    end
    rd_chk(STATUS, 1, "TX full", 32'h3);
    for (int i = 0; i < 3; i++) ser(8'(i));
    #(bit_t);
    lvl(16, 3);
    wr(FIFO_CTRL, 32'h86);
    lvl(0, 3);
    wr(FIFO_CTRL, 32'h85);
    lvl(0, 0);
    rd_chk(STATUS, 32'h36, "both empty and idle", 32'h3F);
  endtask
endclass
