// File: ibex_wrapper_exec_seq.sv
// Tác giả: Phạm Chí Đạt
// Load, store, cộng, nhân, nhánh: chương trình ngắn cho kết quả cố định.
class ibex_wrapper_exec_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_exec_seq)
  function new(string name = "ibex_wrapper_exec_seq");
    super.new(name);
  endfunction

  task body();
    prologue();
    li(2, 32'h55);
    op(sw(2, 1, 0));
    op(load(2, 3, 1, 0));
    op(addi(3, 3, 1));
    op(sw(3, 1, 4));
    op(alu(5'h08, 4, 3, 2));
    op(sw(4, 1, 8));
    li(5, 32'h1234_5678);
    op(alu(0, 6, 5, 5));
    op(sw(6, 1, 12));
    epilogue();
    run_prog();
    mem_chk(Data, 32'h55, "sw");
    mem_chk(Data + 4, 32'h56, "lw, addi");
    mem_chk(Data + 8, 32'h56 * 32'h55, "mul");
    mem_chk(Data + 12, 32'h2468_ACF0, "lui, add");
    sbx.chk(sbx.n_fetch > 10 && sbx.n_data == 6, "fetch on M0, data on M1");
  endtask
endclass
