// File: timer_wdt_seq.sv
// Tác giả: Phạm Chí Đạt
// Watchdog: bark đúng BARK tick, bite đúng BITE tick, pet đều thì không bark.
class timer_wdt_seq extends timer_base_seq;
  `uvm_object_utils(timer_wdt_seq)
  function new(string name = "timer_wdt_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wdt_start(100, 250);
    repeat (5) begin
      clk_n(60);
      wr(WDT_PET, Magic);
    end
    rd_chk(INTR_STATE, 0, "no bark while petted");
    wr(WDT_CTRL, 0);
    wr(WDT_CTRL, 1);
    irq_after(n);
    sb.chk_eq(n, 100, "bark time");
    rd_chk(INTR_STATE, 4, "bark flag");
    wr(WDT_CTRL, 0);
    wr(INTR_STATE, 4);
    wr(WDT_CTRL, 1);
    rst_after(n);
    sb.chk_eq(n, 250, "bite time");
    rd_chk(WDT_COUNT, 250, "counter stops at BITE");
  endtask
endclass
