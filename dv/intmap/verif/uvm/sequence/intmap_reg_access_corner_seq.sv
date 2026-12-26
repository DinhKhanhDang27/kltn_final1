// File: intmap_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau.
class intmap_reg_access_corner_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_reg_access_corner_seq)
  function new(string name = "intmap_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(ENABLE, 32'h7FFF, 32'h1);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(ENABLE, 32'h7FFF);
  endtask
endclass
