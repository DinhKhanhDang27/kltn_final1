// File: ibex_wrapper_mem_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Truy cập lệch qua ranh giới word: Ibex tách thành hai giao dịch, dữ liệu vẫn đúng.
class ibex_wrapper_mem_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_mem_corner_seq)
  function new(string name = "ibex_wrapper_mem_corner_seq");
    super.new(name);
  endfunction

  task body();
    prologue();
    li(2, 32'h1122_3344);
    for (int i = 1; i < 4; i++) begin
      op(sw(2, 1, 12'(16 * i + i)));
      op(load(2, 3, 1, 12'(16 * i + i)));
      op(sw(3, 1, 12'(128 + 4 * i)));
    end
    op(store(1, 2, 1, 67));
    op(load(5, 3, 1, 67));
    op(sw(3, 1, 144));
    epilogue();
    run_prog();
    for (int i = 1; i < 4; i++) begin
      mem_chk(Data + 16 * i, 32'h1122_3344 << (8 * i), $sformatf("sw offset %0d, low word", i));
      mem_chk(Data + 16 * i + 4, 32'h1122_3344 >> (32 - 8 * i), $sformatf(
              "sw offset %0d, high word", i));
      mem_chk(Data + 128 + 4 * i, 32'h1122_3344, $sformatf("lw offset %0d", i));
    end
    mem_chk(Data + 64, 32'h4400_0000, "sh crossing, low word");
    mem_chk(Data + 68, 32'h0000_0033, "sh crossing, high word");
    mem_chk(Data + 144, 32'h3344, "lhu crossing");
  endtask
endclass
