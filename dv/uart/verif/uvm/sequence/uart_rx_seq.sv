// File: uart_rx_seq.sv
// Tác giả: Phạm Chí Đạt
// Thu đủ 256 giá trị byte, đúng thứ tự.
class uart_rx_seq extends uart_base_seq;
  `uvm_object_utils(uart_rx_seq)
  function new(string name = "uart_rx_seq");
    super.new(name);
  endfunction

  task body();
    setup();
    for (int i = 0; i < 256; i += 8) begin
      for (int k = 0; k < 8; k++) ser(i + k);
      for (int k = 0; k < 8; k++) get(i + k);
    end
    rd_chk(INTR_STATE, 0, "no receive error", Ovf | FErr);
  endtask
endclass
