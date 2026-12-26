// File: sysctrl_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau.
class sysctrl_reg_access_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_reg_access_corner_seq)
  function new(string name = "sysctrl_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(SCRATCH0, 32'hFFFF_FFFF, 32'h1C);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(SCRATCH0, 32'hFFFF_FFFF);
  endtask
endclass
