// File: timer_periodic_seq.sv
// Tác giả: Phạm Chí Đạt
// Chu kỳ: khoảng cách hai ngắt đúng CMP clock, COUNT quay về 0.
class timer_periodic_seq extends timer_base_seq;
  `uvm_object_utils(timer_periodic_seq)
  function new(string name = "timer_periodic_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n, cmp[3] = '{20, 33, 500};
    realtime t0;
    wr(INTR_ENABLE, 1);
    foreach (cmp[i]) begin
      wr(TIMER0_CMP, cmp[i]);
      wr(TIMER0_CTRL, 3);
      irq_after(n);
      sb.chk_eq(n, cmp[i], "first period");
      repeat (5) begin
        t0 = $realtime;
        wr(INTR_STATE, 1);
        irq_after(n);
        sb.chk_eq(int'(($realtime - t0) / 20ns), cmp[i], "interrupt period");
      end
      wr(TIMER0_CTRL, 0);
      wr(INTR_STATE, 1);
    end
  endtask
endclass
