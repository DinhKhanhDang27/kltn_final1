// File: uart_tx_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// tx_en = 0 giữ byte trong FIFO; tắt giữa khung vẫn gửi xong; txrst không cắt byte đang gửi.
class uart_tx_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_tx_corner_seq)
  function new(string name = "uart_tx_corner_seq");
    super.new(name);
  endfunction

  task body();
    setup(NcoFast, 0);
    put(8'h3C);
    put(8'hC3);
    #(20 * bit_t);
    lvl(2, 0);
    sb.chk_eq(sbx.frames.size(), 0, "nothing sent while tx_en=0");
    setup(NcoFast, 1);
    #(3 * bit_t);
    setup(NcoFast, 0);
    #(12 * bit_t);
    sb.chk_eq(sbx.frames.size(), 1, "current frame completes");
    lvl(1, 0);
    setup(NcoFast, 1);
    put(8'h11, 0);
    #(3 * bit_t);
    wr(FIFO_CTRL, 32'h86);
    lvl(0, 0);
    rd_chk(STATUS, 2, "not idle while shifting", 32'h6);
    tx_drain();
    sb.chk_eq(sbx.frames.size(), 2, "txrst drops queued byte only");
  endtask
endclass
