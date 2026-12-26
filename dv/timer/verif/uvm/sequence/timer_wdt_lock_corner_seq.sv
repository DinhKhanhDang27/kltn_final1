// File: timer_wdt_lock_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Khóa khi chưa bật bị bỏ qua; pause dừng bộ đếm, timer thường vẫn chạy, pet vẫn nhận.
class timer_wdt_lock_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_wdt_lock_corner_seq)
  function new(string name = "timer_wdt_lock_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a, b;
    wr(WDT_CTRL, 2);
    rd_chk(WDT_CTRL, 32'h2, "lock ignored while inactive");
    wdt_start(50, 100);
    wr(TIMER0_CTRL, 1);
    clk_n(20);
    cfg.ctrl_vif.pause <= 1;
    clk_n(2);
    rd(WDT_COUNT, a);
    clk_n(300);
    rd(WDT_COUNT, b);
    sb.chk_eq(b, a, "paused counter");
    rd(TIMER0_COUNT, a);
    sb.chk(a > 300, "timer runs during pause");
    wr(WDT_PET, Magic);
    rd_chk(WDT_COUNT, 0, "pet accepted while paused");
    cfg.ctrl_vif.pause <= 0;
    clk_n(110);
    sb.chk_eq(cfg.ctrl_vif.wdt_rst, 1, "bites after resume");
  endtask
endclass
