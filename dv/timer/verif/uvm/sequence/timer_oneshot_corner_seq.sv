// File: timer_oneshot_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// CMP = 0 và 1, CMP lớn hơn 16 bit, hạ CMP xuống dưới COUNT khi đang chạy.
class timer_oneshot_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_oneshot_corner_seq)
  function new(string name = "timer_oneshot_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wr(INTR_ENABLE, 1);
    for (int unsigned c = 0; c < 2; c++) begin
      wr(TIMER0_CMP, c);
      wr(TIMER0_CTRL, 1);
      irq_after(n);
      sb.chk_eq(n, 1, "CMP 0 and 1 hit on first tick");
      wr(TIMER0_CTRL, 0);
      wr(INTR_STATE, 1);
    end
    wr(TIMER0_CMP, 65600);
    wr(TIMER0_CTRL, 1);
    irq_after(n);
    sb.chk_eq(n, 65600, "CMP above 16 bits");
    wr(TIMER0_CTRL, 0);
    wr(INTR_STATE, 1);
    wr(TIMER0_CMP, 1000000);
    wr(TIMER0_CTRL, 1);
    clk_n(500);
    wr(TIMER0_CMP, 3);
    irq_after(n, 100);
    sb.chk_eq(n, 1, "CMP lowered below COUNT hits next tick");
  endtask
endclass
