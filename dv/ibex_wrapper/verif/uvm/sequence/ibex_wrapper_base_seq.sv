// File: ibex_wrapper_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: ráp chương trình, đặt bảng vector, chạy từ reset và chờ dấu kết thúc.
class ibex_wrapper_base_seq extends ibex_wrapper_prog_base_seq;
  `uvm_object_utils(ibex_wrapper_base_seq)
  function new(string name = "ibex_wrapper_base_seq");
    super.new(name);
  endfunction

  task start_cpu(bit [31:0] boot = 0);
    cfg.ctrl_vif.rst_n <= 0;
    cfg.ctrl_vif.boot_addr <= boot;
    put(boot + 32'h80, jal(0, 21'(Prog - boot - 32'h80)));
    foreach (p[i]) put(Prog + 4 * i, p[i]);
    dmem.poke(Done, 0);
    for (int i = 0; i < 256; i++) dmem.poke(Traps + 4 * i, 0);
    clk_n(5);
    sbx.n_fetch = 0;
    cfg.ctrl_vif.rst_n <= 1;
  endtask

  task wait_done(int unsigned max = 20000);
    for (int unsigned i = 0; i < max && dmem.peek(Done) != 32'hD0D0; i++) clk_n(1);
    sbx.chk_eq(dmem.peek(Done), 32'hD0D0, "program finished");
  endtask

  task run_prog();
    start_cpu();
    wait_done();
  endtask

  function void mem_chk(bit [31:0] a, bit [31:0] e, string what);
    sbx.chk_eq(dmem.peek(a), e, what);
  endfunction

  function void trap_chk(int unsigned n, bit [31:0] cause, string what);
    mem_chk(Traps + 8 * n, cause, {what, " mcause"});
  endfunction

  // Bật mie = mask, mstatus.MIE = en rồi lặp
  function void irq_prog(bit [31:0] mask, bit en);
    p.delete();
    prologue();
    li(30, mask);
    op(csrrw(0, Mie, 30));
    op(itype(7'h73, 6, 0, en ? 8 : 0, Mstatus));
    op(jal(0, 0));
    n_trap = 0;
  endfunction

  // Chờ một mục mới trong danh sách trap, so mcause, hạ mọi ngắt và bỏ qua các mục lặp do ngắt mức
  task one_irq(bit [31:0] cause, string what);
    virtual ibex_wrapper_ctrl_if v = cfg.ctrl_vif;
    for (int i = 0; i < 300 && dmem.peek(Traps + 8 * n_trap) == 0; i++) clk_n(1);
    trap_chk(n_trap, cause, what);
    v.irq_timer <= 0;
    v.irq_software <= 0;
    v.irq_fast <= 0;
    clk_n(150);
    while (dmem.peek(Traps + 8 * n_trap) != 0) n_trap++;
  endtask
endclass
