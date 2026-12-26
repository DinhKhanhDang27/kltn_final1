// File: timer_mode64_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nhớ sang word cao ở biên 32 bit; so sánh dùng cả 64 bit; tắt mode64 khi đang chạy.
class timer_mode64_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_mode64_corner_seq)
  function new(string name = "timer_mode64_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(TIMER1_CMP, 1);
    wr(TIMER0_CMP, 8);
    wr(TIMER0_CTRL, 5);
    cfg.ctrl_vif.deposit(64'h0000_0000_FFFF_FFF0);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.irq_timer, 0, "low word above CMP but high word below");
    clk_n(30);
    rd_chk(TIMER1_COUNT, 1, "carry into high word");
    sb.chk_eq(cfg.ctrl_vif.irq_timer, 1, "level after carry");
    cfg.ctrl_vif.deposit('1);
    clk_n(3);
    rd_chk(TIMER1_COUNT, 0, "wraps at 2^64");
    sb.chk_eq(cfg.ctrl_vif.irq_timer, 0, "level low after wrap");
    cfg.ctrl_vif.deposit(64'h0000_0002_0000_0000);
    clk_n(2);
    wr(TIMER0_CTRL, 1);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq_timer, 0, "level low when mode64 off");
    clk_n(20);
    rd_chk(INTR_STATE, 1, "channel 0 runs again in 32-bit mode");
  endtask
endclass
