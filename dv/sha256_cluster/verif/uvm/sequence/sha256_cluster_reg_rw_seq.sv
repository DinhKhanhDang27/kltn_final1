// File: sha256_cluster_reg_rw_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi mẫu, walking 1 và walking 0 vào phần RW rồi đọc lại.
class sha256_cluster_reg_rw_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_reg_rw_seq)
  function new(string name = "sha256_cluster_reg_rw_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    string skip[$];
    bit [31:0] pats[5] = '{32'hFFFF_FFFF, 32'h5555_5555, 32'hAAAA_AAAA, 32'h0123_4567, 32'h0};
    get_regs(regs);
    foreach (pats[i]) chk_rw(regs, pats[i], skip);
    for (int b = 0; b < 32; b++) begin
      chk_rw(regs, 32'h1 << b, skip);
      chk_rw(regs, ~(32'h1 << b), skip);
    end
  endtask
endclass
