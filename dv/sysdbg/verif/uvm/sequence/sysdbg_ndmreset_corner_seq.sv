// File: sysdbg_ndmreset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// ndmreset khi hart đang dừng: ndmreset_o lên, DM còn sống, havereset theo ack và xóa được.
class sysdbg_ndmreset_corner_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_ndmreset_corner_seq)
  function new(string name = "sysdbg_ndmreset_corner_seq");
    super.new(name);
  endfunction

  task body();
    virtual sysdbg_ctrl_if v = cfg.ctrl_vif;
    activate();
    rd_chk(Dmstatus, 32'hC_0000, "havereset after power-on", 32'hC_0000);
    wr(Dmcontrol, AckReset | Active);
    rd_chk(Dmstatus, 0, "havereset acknowledged", 32'hC_0000);
    halt();
    wr(Dmcontrol, 2 | Active);
    clk_n(4);
    sbx.chk_eq({v.ndmreset, v.dmactive}, 3, "ndmreset_o high, DM active");
    rd_chk(Dmcontrol, 3, "dmcontrol readback", 3);
    rd_chk(Dmstatus, 32'hC00, "hart not halted", 32'hF00);
    wr(Dmcontrol, Active);
    clk_n(4);
    sbx.chk_eq(v.ndmreset, 0, "ndmreset_o low");
    v.ndmreset_ack <= 1;
    clk_n(1);
    v.ndmreset_ack <= 0;
    clk_n(4);
    rd_chk(Dmstatus, 32'hC_0000, "havereset after ack", 32'hC_0000);
    wr(Dmcontrol, AckReset | Active);
    rd_chk(Dmstatus, 0, "havereset cleared", 32'hC_0000);
    wr(Data0, 32'hA5A5_A5A5);
    rd_chk(Data0, 32'hA5A5_A5A5, "DM alive");
  endtask
endclass
