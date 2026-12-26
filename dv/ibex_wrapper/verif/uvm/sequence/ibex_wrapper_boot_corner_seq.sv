// File: ibex_wrapper_boot_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// boot_addr_i khác 0: lệnh đầu tiên nạp ở boot_addr + 0x80.
class ibex_wrapper_boot_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_boot_corner_seq)
  function new(string name = "ibex_wrapper_boot_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] b[3] = '{32'h400, 32'h1_0000, 32'h0};
    prologue();
    epilogue();
    foreach (b[i]) begin
      start_cpu(b[i]);
      wait_done();
      sbx.chk_eq(sbx.first_fetch, b[i] + 32'h80, "first fetch address");
    end
  endtask
endclass
