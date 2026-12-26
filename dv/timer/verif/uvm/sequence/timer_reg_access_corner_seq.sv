// File: timer_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau.
class timer_reg_access_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_reg_access_corner_seq)
  function new(string name = "timer_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(INTR_ENABLE, 32'hF, 32'hC);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(INTR_ENABLE, 32'hF);
  endtask
endclass
