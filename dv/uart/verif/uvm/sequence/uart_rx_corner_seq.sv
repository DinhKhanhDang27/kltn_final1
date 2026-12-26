// File: uart_rx_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lệch baud 2%, xung hẹp bị bỏ, stop sai, break một lỗi, khung sau vẫn đúng, tắt rx giữa khung.
class uart_rx_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_rx_corner_seq)
  function new(string name = "uart_rx_corner_seq");
    super.new(name);
  endfunction

  real pct[2] = '{98.0, 102.0};

  task body();
    setup();
    foreach (pct[i]) begin
      for (int k = 0; k < 6; k++) ser(8'h95 + 8'(k * 29), 1, bit_t * pct[i] / 100.0);
      #(bit_t);
      for (int k = 0; k < 6; k++) get(8'h95 + 8'(k * 29));
    end
    cfg.ctrl_vif.rx = 0;
    #(bit_t * 0.4);
    cfg.ctrl_vif.rx = 1;
    #(12 * bit_t);
    lvl(0, 0);
    rd_chk(INTR_STATE, 0, "narrow pulse ignored", FErr);
    ser(8'h77, 0);
    #(2 * bit_t);
    lvl(0, 0);
    rd_chk(INTR_STATE, FErr, "bad stop bit", FErr);
    wr(INTR_STATE, FErr);
    cfg.ctrl_vif.rx = 0;
    #(25 * bit_t);
    rd_chk(INTR_STATE, FErr, "break reported", FErr);
    wr(INTR_STATE, FErr);
    cfg.ctrl_vif.rx = 1;
    #(3 * bit_t);
    rd_chk(INTR_STATE, 0, "break reported once", FErr);
    ser(8'h5A);
    get(8'h5A);
    fork
      ser(8'h0F);
      #(4 * bit_t) setup(NcoFast, 1, 0);
    join
    setup();
    lvl(0, 0);
  endtask
endclass
