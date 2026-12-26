// File: ibex_wrapper_mem_seq.sv
// Tác giả: Phạm Chí Đạt
// sb, sh, sw ghi đúng byte; lb, lbu, lh, lhu, lw mở rộng dấu đúng.
class ibex_wrapper_mem_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_mem_seq)
  function new(string name = "ibex_wrapper_mem_seq");
    super.new(name);
  endfunction

  task body();
    prologue();
    li(2, 32'hAABB_C3DD);
    for (int i = 0; i < 4; i++) op(store(0, 2, 1, 12'(5 * i)));
    op(store(1, 2, 1, 16));
    op(store(1, 2, 1, 22));
    op(sw(2, 1, 24));
    for (int i = 0; i < 4; i++) begin
      op(load(0, 3, 1, 12'(24 + i)));
      op(sw(3, 1, 12'(64 + 8 * i)));
      op(load(4, 3, 1, 12'(24 + i)));
      op(sw(3, 1, 12'(68 + 8 * i)));
    end
    op(load(1, 3, 1, 24));
    op(sw(3, 1, 96));
    op(load(5, 3, 1, 26));
    op(sw(3, 1, 100));
    epilogue();
    for (int i = 0; i < 6; i++) dmem.poke(Data + 4 * i, 32'h1111_1111);
    run_prog();
    for (int i = 0; i < 4; i++) begin
      mem_chk(Data + 4 * i, (32'h1111_1111 & ~(32'hFF << (8 * i))) | (32'hDD << (8 * i)), $sformatf(
              "sb lane %0d", i));
      mem_chk(Data + 64 + 8 * i, 32'(signed'(8'(32'hAABB_C3DD >> (8 * i)))), $sformatf(
              "lb lane %0d", i));
      mem_chk(Data + 68 + 8 * i, 8'(32'hAABB_C3DD >> (8 * i)), $sformatf("lbu lane %0d", i));
    end
    mem_chk(Data + 16, 32'h1111_C3DD, "sh low");
    mem_chk(Data + 20, 32'hC3DD_1111, "sh high");
    mem_chk(Data + 96, 32'hFFFF_C3DD, "lh");
    mem_chk(Data + 100, 32'h0000_AABB, "lhu");
  endtask
endclass
