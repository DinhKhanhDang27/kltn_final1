// File: uart_loopback_seq.sv
// Tác giả: Phạm Chí Đạt
// Loopback: bộ thu nhận lại mọi byte phát, chân phát vẫn hoạt động.
class uart_loopback_seq extends uart_base_seq;
  `uvm_object_utils(uart_loopback_seq)
  function new(string name = "uart_loopback_seq");
    super.new(name);
  endfunction

  task body();
    bit [7:0] d[$];
    setup(NcoFast, 1, 1, 1);
    repeat (12) d.push_back(rnd());
    foreach (d[i]) put(d[i]);
    foreach (d[i]) get(d[i]);
    tx_drain();
    lvl(0, 0);
  endtask
endclass
