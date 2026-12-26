// File: uart_reg_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc mọi thanh ghi sau reset, so với bảng thanh ghi.
class uart_reg_reset_seq extends uart_base_seq;
  `uvm_object_utils(uart_reg_reset_seq)
  function new(string name = "uart_reg_reset_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_reset_values(regs);
  endtask
endclass
