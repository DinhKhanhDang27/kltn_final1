// File: ibex_wrapper_trap_seq.sv
// Tác giả: Phạm Chí Đạt
// ecall, ebreak và lệnh không hợp lệ: mcause, mepc đúng, chương trình chạy tiếp sau mret.
class ibex_wrapper_trap_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_trap_seq)
  function new(string name = "ibex_wrapper_trap_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned at[3];
    ins_t bad[3] = '{Ecall, Ebreak, 32'hFFFF_FFFF};
    bit [31:0] cause[3] = '{11, 3, 2};
    prologue();
    foreach (bad[i]) begin
      at[i] = Prog + 4 * p.size();
      op(bad[i]);
    end
    epilogue();
    run_prog();
    foreach (bad[i]) begin
      trap_chk(i, cause[i], $sformatf("trap %0d", i));
      mem_chk(Traps + 8 * i + 4, at[i], $sformatf("trap %0d mepc", i));
    end
    sbx.chk_eq(cfg.ctrl_vif.double_fault, 0, "no double fault");
  endtask
endclass
