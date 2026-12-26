// File: ibex_wrapper_sleep_seq.sv
// Tác giả: Phạm Chí Đạt
// wfi đưa core_sleep_o lên 1; ngắt timer đánh thức và chương trình chạy tiếp.
class ibex_wrapper_sleep_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_sleep_seq)
  function new(string name = "ibex_wrapper_sleep_seq");
    super.new(name);
  endfunction

  task body();
    prologue();
    li(30, 32'h80);
    op(csrrw(0, Mie, 30));
    op(Wfi);
    epilogue();
    start_cpu();
    clk_n(600);
    sbx.chk_eq(cfg.ctrl_vif.core_sleep, 1, "asleep");
    mem_chk(Done, 0, "stopped at wfi");
    cfg.ctrl_vif.irq_timer <= 1;
    wait_done(500);
    mem_chk(Traps, 0, "MIE = 0: wake without trap");
    cfg.ctrl_vif.irq_timer <= 0;
  endtask
endclass
