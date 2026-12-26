// File: uart_tx_seq.sv
// Tác giả: Phạm Chí Đạt
// Phát các byte tiêu biểu ở baud mặc định; hai khung liên tiếp cách đúng 160 tick.
class uart_tx_seq extends uart_base_seq;
  `uvm_object_utils(uart_tx_seq)
  function new(string name = "uart_tx_seq");
    super.new(name);
  endfunction

  task body();
    bit [7:0] d[4] = '{8'h00, 8'hFF, 8'h55, 8'hA6};
    real gap;
    setup(16'd2416);
    foreach (d[i]) put(d[i]);
    tx_drain();
    sb.chk_eq(sbx.frames.size(), 4, "frames sent");
    for (int i = 1; i < sbx.frames.size(); i++) begin
      gap = (sbx.frames[i].t0 - sbx.frames[i-1].t0 - 10 * bit_t) / 20ns;
      sb.chk(gap <= 2.0 && gap >= -2.0, $sformatf("frame spacing off by %0.2f clocks", gap));
    end
    sb.chk_eq(cfg.ctrl_vif.tx, 1, "line idles high");
  endtask
endclass
