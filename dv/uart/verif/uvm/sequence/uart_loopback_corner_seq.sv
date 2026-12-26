// File: uart_loopback_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Loopback bỏ qua chân thu; tắt loopback thì không nghe bộ phát.
class uart_loopback_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_loopback_corner_seq)
  function new(string name = "uart_loopback_corner_seq");
    super.new(name);
  endfunction

  task body();
    setup(NcoFast, 1, 1, 1);
    ser(8'h12);
    #(2 * bit_t);
    lvl(0, 0);
    setup(NcoFast, 1, 1, 0);
    put(8'h34);
    tx_drain();
    #(2 * bit_t);
    lvl(0, 0);
    ser(8'h56);
    get(8'h56);
  endtask
endclass
