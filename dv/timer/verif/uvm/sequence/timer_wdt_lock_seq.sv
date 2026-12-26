// File: timer_wdt_lock_seq.sv
// Tác giả: Phạm Chí Đạt
// Khóa khi đang bật: ghi en = 0 không tắt được, vẫn bite.
class timer_wdt_lock_seq extends timer_base_seq;
  `uvm_object_utils(timer_wdt_lock_seq)
  function new(string name = "timer_wdt_lock_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wdt_start(20, 200);
    wr(WDT_CTRL, 3);
    rd_chk(WDT_CTRL, 32'h303, "active and locked");
    wr(WDT_CTRL, 0);
    rd_chk(WDT_CTRL, 32'h300, "still active after en=0");
    rst_after(n);
    sb.chk_eq(cfg.ctrl_vif.wdt_rst, 1, "locked watchdog bites");
  endtask
endclass
