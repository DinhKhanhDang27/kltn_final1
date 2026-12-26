// File: gpio_reg_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc mọi thanh ghi sau reset, so với bảng thanh ghi.
class gpio_reg_reset_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_reg_reset_seq)
  function new(string name = "gpio_reg_reset_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_reset_values(regs);
  endtask
endclass
