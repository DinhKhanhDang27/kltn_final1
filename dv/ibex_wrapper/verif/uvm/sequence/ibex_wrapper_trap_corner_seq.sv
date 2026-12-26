// File: ibex_wrapper_trap_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngoại lệ ngay trong trình xử lý ngoại lệ: double_fault_seen_o lên.
class ibex_wrapper_trap_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_trap_corner_seq)
  function new(string name = "ibex_wrapper_trap_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit seen = 0;
    prologue();
    op(Ecall);
    epilogue();
    put(32'h340, Ecall);
    start_cpu();
    repeat (1000) begin
      clk_n(1);
      seen |= (cfg.ctrl_vif.double_fault === 1);
    end
    sbx.chk(seen, "double fault reported");
    mem_chk(Done, 0, "program does not finish");
  endtask
endclass
