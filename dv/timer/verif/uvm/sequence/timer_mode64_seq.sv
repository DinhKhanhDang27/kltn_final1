// File: timer_mode64_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghép 64 bit: irq_timer là mức COUNT64 >= CMP64; hai kênh 32 bit bị vô hiệu.
class timer_mode64_seq extends timer_base_seq;
  `uvm_object_utils(timer_mode64_seq)
  function new(string name = "timer_mode64_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n = 0;
    wr(INTR_ENABLE, 3);
    wr(TIMER1_CMP, 0);
    wr(TIMER0_CMP, 100);
    wr(TIMER0_CTRL, 4);
    wr(TIMER1_CTRL, 1);
    wr(TIMER0_CTRL, 5);
    while (!cfg.ctrl_vif.irq_timer && n < 500) begin
      clk_n(1);
      n++;
    end
    sb.chk_eq(n, 100, "COUNT64 reaches CMP64");
    rd_chk(INTR_STATE, 0, "32-bit channels do not fire");
    rd_chk(TIMER0_CTRL, 5, "done stays 0");
    wr(TIMER0_CMP, 100000);
    sb.chk_eq(cfg.ctrl_vif.irq_timer, 0, "raising CMP64 drops the level");
    wr(TIMER0_CTRL, 4);
    rd_chk(TIMER0_COUNT, 0, "en=0 clears COUNT64");
  endtask
endclass
