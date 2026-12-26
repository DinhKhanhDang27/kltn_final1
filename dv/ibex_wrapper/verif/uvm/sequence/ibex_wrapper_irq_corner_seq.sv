// File: ibex_wrapper_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// MIE = 0 hoặc mie tắt thì không vào; mọi ngắt fast; fast, phần mềm, timer cùng lúc theo đúng ưu tiên.
// Ưu tiên giữa hai ngắt fast không kiểm ở đây: xsim tính sai vòng lặp của Ibex (docs/uvm_bug_report.md).
class ibex_wrapper_irq_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_irq_corner_seq)
  function new(string name = "ibex_wrapper_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    virtual ibex_wrapper_ctrl_if v = cfg.ctrl_vif;
    for (int c = 0; c < 2; c++) begin
      irq_prog(c ? 0 : 32'h7FFF_0088, c);
      start_cpu();
      v.irq_timer <= 1;
      v.irq_fast  <= '1;
      clk_n(500);
      mem_chk(Traps, 0, c ? "all masked by mie" : "global MIE = 0");
      v.irq_timer <= 0;
      v.irq_fast  <= 0;
    end
    irq_prog(32'h7FFF_0088, 1);
    start_cpu();
    clk_n(400);
    for (int i = 0; i < 15; i++) begin
      v.irq_fast <= 15'd1 << i;
      one_irq(32'h8000_0010 + i, $sformatf("fast %0d", i));
    end
    v.irq_timer <= 1;
    v.irq_software <= 1;
    v.irq_fast <= 15'h0008;
    one_irq(32'h8000_0013, "priority: fast first");
    v.irq_timer <= 1;
    v.irq_software <= 1;
    one_irq(32'h8000_0003, "priority: software before timer");
  endtask
endclass
