// File: uart_baud_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Quét NCO từ chậm tới lớn nhất, cả phát và thu.
class uart_baud_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_baud_corner_seq)
  function new(string name = "uart_baud_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [15:0] nco[5] = '{16'd2416, 16'd5000, 16'h4000, 16'hA5A5, 16'hFFFF};
    foreach (nco[i]) begin
      setup(nco[i]);
      #(2 * bit_t);
      fork
        begin
          put(8'h5A);
          put(8'hE1);
        end
        ser(8'hB4);
      join
      get(8'hB4);
      tx_drain();
    end
  endtask
endclass
