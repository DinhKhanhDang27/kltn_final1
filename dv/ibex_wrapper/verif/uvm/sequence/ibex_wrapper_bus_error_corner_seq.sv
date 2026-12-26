// File: ibex_wrapper_bus_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lỗi AXI thành ngoại lệ: đọc mcause 5, ghi 7, nạp lệnh 1; lỗi không làm treo CPU.
class ibex_wrapper_bus_error_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_bus_error_corner_seq)
  function new(string name = "ibex_wrapper_bus_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    dmem.err_resp[32'h1100>>2] = 2;
    dmem.err_resp[32'h1104>>2] = 3;
    imem.err_resp[32'h3000>>2] = 3;
    prologue();
    li(2, 32'hCAFE);
    op(load(2, 2, 1, 12'h100));
    op(sw(2, 1, 12'h104));
    op(sw(2, 1, 0));
    li(3, 32'h3000);
    li(31, Prog + 4 * (p.size() + 3) - 32'h3000);
    op(jalr(0, 3));
    epilogue();
    run_prog();
    trap_chk(0, 5, "load error");
    trap_chk(1, 7, "store error");
    trap_chk(2, 1, "fetch error");
    mem_chk(Traps + 20, 32'h3000, "fetch error mepc");
    mem_chk(Data, 32'hCAFE, "failed load leaves register");
  endtask
endclass
