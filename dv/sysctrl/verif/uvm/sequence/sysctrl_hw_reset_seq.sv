// File: sysctrl_hw_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Xung wdt và ndmreset một clock: rst_sys_n thấp đúng ResetCycles + 2, đặt đúng cause.
class sysctrl_hw_reset_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_hw_reset_seq)
  function new(string name = "sysctrl_hw_reset_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    wait_up();
    wr(RESET_CAUSE, 15);
    src_pulse(0);
    measure_low(n);
    sb.chk_eq(n, cfg.ResetCycles + 2, "watchdog reset length");
    rd_chk(RESET_CAUSE, 2, "cause wdt");
    wr(RESET_CAUSE, 2);
    src_pulse(1);
    measure_low(n);
    sb.chk_eq(n, cfg.ResetCycles + 2, "debug reset length");
    rd_chk(RESET_CAUSE, 8, "cause dm");
  endtask
endclass
