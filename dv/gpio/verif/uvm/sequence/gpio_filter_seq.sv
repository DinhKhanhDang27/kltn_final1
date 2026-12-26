// File: gpio_filter_seq.sv
// Tác giả: Phạm Chí Đạt
// Xung đủ N chu kỳ được nhận, xung ngắn hơn bị loại.
class gpio_filter_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_filter_seq)
  function new(string name = "gpio_filter_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n[4] = '{2, 5, 16, 100};
    wr(FILTER_EN, '1);
    wr(INTR_RISE_EN, 1);
    foreach (n[i]) begin
      wr(FILTER_CYCLES, n[i]);
      pulse(1, n[i] - 1, n[i] + 6);
      rd_chk(INTR_STATUS, 0, $sformatf("pulse %0d rejected at N=%0d", n[i] - 1, n[i]));
      pulse(1, n[i], n[i] + 6);
      rd_chk(INTR_STATUS, 1, $sformatf("pulse %0d accepted at N=%0d", n[i], n[i]));
      wr(INTR_STATUS, 1);
    end
  endtask
endclass
