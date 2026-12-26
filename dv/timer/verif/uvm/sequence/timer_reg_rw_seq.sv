// File: timer_reg_rw_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi mẫu, walking 1 và walking 0 vào phần RW rồi đọc lại.
class timer_reg_rw_seq extends timer_base_seq;
  `uvm_object_utils(timer_reg_rw_seq)
  function new(string name = "timer_reg_rw_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    string skip[$];
    bit [31:0] pats[5] = '{32'hFFFF_FFFF, 32'h5555_5555, 32'hAAAA_AAAA, 32'h0123_4567, 32'h0};
    get_regs(regs);
    skip.push_back("WDT_CTRL");
    foreach (pats[i]) chk_rw(regs, pats[i], skip);
    for (int b = 0; b < 32; b++) begin
      chk_rw(regs, 32'h1 << b, skip);
      chk_rw(regs, ~(32'h1 << b), skip);
    end
  endtask
endclass
