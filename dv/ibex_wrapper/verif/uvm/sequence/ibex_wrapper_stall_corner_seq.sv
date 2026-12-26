// File: ibex_wrapper_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bộ nhớ chậm ngẫu nhiên trên cả hai cổng: chương trình vẫn đúng.
class ibex_wrapper_stall_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_stall_corner_seq)
  function new(string name = "ibex_wrapper_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned pct[3] = '{80, 40, 15};
    prologue();
    li(2, 0);
    for (int i = 0; i < 32; i++) begin
      op(load(2, 3, 1, 12'(4 * i)));
      op(alu(0, 2, 2, 3));
      op(sw(2, 1, 12'(256 + 4 * i)));
    end
    epilogue();
    foreach (pct[k]) begin
      bit [31:0] s = 0;
      imem.ready_pct = pct[k];
      imem.valid_pct = pct[k];
      dmem.ready_pct = pct[k];
      dmem.valid_pct = pct[k];
      for (int i = 0; i < 32; i++) dmem.poke(Data + 4 * i, rnd());
      run_prog();
      for (int i = 0; i < 32; i++) begin
        s += dmem.peek(Data + 4 * i);
        mem_chk(Data + 256 + 4 * i, s, $sformatf("running sum %0d at %0d percent", i, pct[k]));
      end
    end
  endtask
endclass
