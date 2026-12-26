// File: ibex_wrapper_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt timer, phần mềm và fast 0 đi tới trình xử lý với mcause đúng rồi quay về chương trình.
class ibex_wrapper_irq_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_irq_seq)
  function new(string name = "ibex_wrapper_irq_seq");
    super.new(name);
  endfunction

  task body();
    virtual ibex_wrapper_ctrl_if v = cfg.ctrl_vif;
    irq_prog(32'h0001_0088, 1);
    start_cpu();
    clk_n(400);
    mem_chk(Traps, 0, "no interrupt yet");
    v.irq_timer <= 1;
    one_irq(32'h8000_0007, "timer");
    v.irq_software <= 1;
    one_irq(32'h8000_0003, "software");
    v.irq_fast <= 1;
    one_irq(32'h8000_0010, "fast 0");
  endtask
endclass
