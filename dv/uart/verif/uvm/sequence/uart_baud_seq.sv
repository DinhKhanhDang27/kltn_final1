// File: uart_baud_seq.sv
// Tác giả: Phạm Chí Đạt
// Một NCO chuẩn 115200 baud: phát một byte và thu một byte.
class uart_baud_seq extends uart_base_seq;
  `uvm_object_utils(uart_baud_seq)
  function new(string name = "uart_baud_seq");
    super.new(name);
  endfunction

  task body();
    setup(16'd2416);
    #(2 * bit_t);
    put(8'h55);
    tx_drain();
    ser(8'hA3);
    get(8'hA3);
  endtask
endclass
