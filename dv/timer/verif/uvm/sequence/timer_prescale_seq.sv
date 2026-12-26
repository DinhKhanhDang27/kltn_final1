// File: timer_prescale_seq.sv
// Tác giả: Phạm Chí Đạt
// Tick đúng một lần mỗi div + 1 clock.
class timer_prescale_seq extends timer_base_seq;
  `uvm_object_utils(timer_prescale_seq)
  function new(string name = "timer_prescale_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned div[4] = '{0, 1, 4, 99};
    bit [31:0] a, b;
    foreach (div[i]) begin
      wr(PRESCALE, div[i]);
      wr(TIMER0_CTRL, 1);
      clk_n(div[i] + 2);
      fork
        rd(TIMER0_COUNT, a);
        clk_n(50 * (div[i] + 1));
      join
      rd(TIMER0_COUNT, b);
      sb.chk_eq(b - a, 50, $sformatf("50 ticks at div %0d", div[i]));
      wr(TIMER0_CTRL, 0);
    end
  endtask
endclass
