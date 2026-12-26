// File: dma_reg_seq.sv
// Tác giả: Phạm Chí Đạt
// Giá trị reset và ghi đọc lại mọi bit RW.
class dma_reg_seq extends dma_base_seq;
  `uvm_object_utils(dma_reg_seq)
  function new(string name = "dma_reg_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    bit [31:0] pat[4] = '{32'hFFFF_FFFF, 32'h5A5A_A5A5, 32'h0F0F_F0F0, 32'h0};
    get_regs(regs);
    foreach (regs[i]) axi_rd_chk(regs[i].offset, regs[i].reset, {regs[i].name, " reset"});
    foreach (pat[p])
      foreach (regs[i])
        if (regs[i].rw != 0) begin
          axi_wr(regs[i].offset, pat[p]);
          axi_rd_chk(regs[i].offset, pat[p] & regs[i].rw, {regs[i].name, " readback"});
        end
  endtask
endclass
