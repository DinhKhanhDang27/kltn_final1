// File: gpio_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau.
class gpio_reg_access_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_reg_access_corner_seq)
  function new(string name = "gpio_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(INTR_EN, 32'hFFFF_FFFF, 32'h34);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(INTR_EN, 32'hFFFF_FFFF);
  endtask
endclass
