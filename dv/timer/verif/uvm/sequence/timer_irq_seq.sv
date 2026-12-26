// File: timer_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Timer 0 hết hạn thì ngắt lên; ghi 1 vào cờ thì ngắt xuống.
class timer_irq_seq extends timer_base_seq;
  `uvm_object_utils(timer_irq_seq)
  function new(string name = "timer_irq_seq");
    super.new(name);
  endfunction

  task body();
    wr(TIMER0_CMP, 10);
    wr(INTR_ENABLE, 1);
    wr(TIMER0_CTRL, 1);
    clk_n(20);
    rd_chk(INTR_STATE, 1, "timer 0 expired");
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "interrupt raised");
    wr(TIMER0_CTRL, 0);
    wr(INTR_STATE, 1);
    rd_chk(INTR_STATE, 0, "flag cleared");
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "interrupt cleared");
  endtask
endclass
