// File: uart_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Song công ngẫu nhiên, rồi reset giữa khung đưa chân phát về nghỉ.
class uart_random_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_random_corner_seq)
  function new(string name = "uart_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [7:0] q[$];
    setup();
    fork
      repeat (60) begin
        poll(STATUS, 1, 0, 2000, "TX has room");
        put(rnd());
        if (rnd_pct(30)) clk_n(rnd_range(1, 600));
      end
      repeat (60) begin
        bit [7:0] d = rnd();
        q.push_back(d);
        ser(d);
        if (rnd_pct(30)) clk_n(rnd_range(1, 400));
      end
      for (int i = 0; i < 60; i++) begin
        wait (q.size() > i);
        get(q[i]);
      end
    join
    tx_drain();
    put(8'h00, 0);
    #(4 * bit_t);
    cfg.ctrl_vif.do_reset(3);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.tx, 1, "TX idle after reset");
    lvl(0, 0);
  endtask
endclass
