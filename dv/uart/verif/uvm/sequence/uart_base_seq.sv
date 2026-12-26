// File: uart_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: đặt baud, gửi byte ra, chờ phát xong, đọc FIFO thu.
class uart_base_seq extends apb_base_seq;
  `uvm_object_utils(uart_base_seq)
  uart_env        env_h;
  uart_config     cfg;
  uart_scoreboard sbx;

  function new(string name = "uart_base_seq");
    super.new(name);
  endfunction

  function void bind_env(uart_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  localparam bit [31:0] TxWm = 1, RxWm = 2, TxE = 4, Ovf = 8, FErr = 16;
  localparam bit [15:0] NcoFast = 16'h8000;  // 32 clock mỗi bit
  realtime bit_t;

  task setup(bit [15:0] nco = NcoFast, bit tx_en = 1, bit rx_en = 1, bit loop = 0);
    bit_t = 20ns * 16.0 * 65536.0 / nco;
    env_h.ser_h.bit_t = bit_t;
    wr(CTRL, {nco, 13'd0, loop, rx_en, tx_en});
  endtask

  task put(bit [7:0] d, bit seen = 1);
    if (seen) sbx.exp_tx.push_back(d);
    wr(WDATA, d);
  endtask

  task tx_drain();
    poll(STATUS, 32'h4, 32'h4, 200000, "transmitter idle");
    #(bit_t);
  endtask

  task ser(bit [7:0] d, bit stop = 1, realtime t = 0);
    env_h.ser_h.send(d, stop, t);
  endtask

  task get(bit [7:0] exp);
    poll(STATUS, 32'h10, 0, 2000, "receive FIFO not empty");
    rd_chk(RDATA, exp, "RX byte");
  endtask

  task lvl(int unsigned tx, int unsigned rx);
    rd_chk(FIFO_STATUS, (rx << 16) | tx, "FIFO levels");
  endtask
endclass
