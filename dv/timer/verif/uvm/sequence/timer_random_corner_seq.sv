// File: timer_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi đọc, pause và reset ngẫu nhiên, so mô hình mỗi chu kỳ.
class timer_random_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_random_corner_seq)
  function new(string name = "timer_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a[13] = '{
        PRESCALE,
        INTR_STATE,
        INTR_ENABLE,
        TIMER0_CTRL,
        TIMER0_CMP,
        TIMER1_CTRL,
        TIMER1_CMP,
        WDT_CTRL,
        WDT_BARK,
        WDT_BITE,
        WDT_PET,
        TIMER0_COUNT,
        WDT_COUNT
    };
    bit [31:0] d;
    int unsigned k;
    repeat (8) begin
      repeat (250) begin
        k = rnd_range(0, 12);
        cfg.ctrl_vif.pause <= rnd_pct(20);
        d = rnd_range(0, 40);
        if (a[k] == PRESCALE) d = rnd_range(0, 3);
        if (a[k] == WDT_PET && rnd_pct(70)) d = Magic;
        if (a[k] == WDT_CTRL) d = rnd_pct(90) ? 1 : 3;
        if (k > 10 || rnd_pct(30)) rd(a[k], d);
        else wr(a[k], d, 4'hF, 0, rnd_pct(50));
        clk_n(rnd_range(0, 8));
      end
      cfg.ctrl_vif.do_reset(2);
      clk_n(1);
    end
  endtask
endclass
