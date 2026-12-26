// File: sha256_cluster_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau.
class sha256_cluster_reg_access_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_reg_access_corner_seq)
  function new(string name = "sha256_cluster_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(IRQ_EN, 32'h3, 32'h1C);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(IRQ_EN, 32'h3);
  endtask
endclass
