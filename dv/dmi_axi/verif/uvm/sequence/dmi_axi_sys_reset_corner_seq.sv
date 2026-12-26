// File: dmi_axi_sys_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset hệ thống khi bus đang bận: hủy giao dịch, sberror 7, dùng lại được.
class dmi_axi_sys_reset_corner_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_sys_reset_corner_seq)
  function new(string name = "dmi_axi_sys_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(Dmcontrol, 1);
    cfg.axi_vif.chk_en = 0;
    mem.stall_r = 1;
    wr(Sbcs, RdOnAddr | Acc32);
    wr(Sbaddr, 32'h600);
    clk_n(5);
    cfg.ctrl_vif.rst_sys_n <= 0;
    clk_n(3);
    cfg.ctrl_vif.rst_sys_n <= 1;
    mem.stall_r = 0;
    clk_n(5);
    cfg.axi_vif.chk_en = 1;
    err_chk(7, 0, "aborted transaction");
    rd_chk(Dmcontrol, 1, "dmactive survives system reset");
    wr(Sbcs, Acc32 | 32'h7000);
    wr(Sbaddr, 32'h604);
    wr(Sbdata, 32'h77);
    idle();
    sbx.chk_eq(mem.peek(32'h604), 32'h77, "works after system reset");
  endtask
endclass
