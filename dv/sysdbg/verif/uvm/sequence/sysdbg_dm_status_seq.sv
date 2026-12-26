// File: sysdbg_dm_status_seq.sv
// Tác giả: Phạm Chí Đạt
// Sau reset DM tắt; dmactive bật DM; dmstatus, hartinfo, halt rồi resume đúng.
class sysdbg_dm_status_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_dm_status_seq)
  function new(string name = "sysdbg_dm_status_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    virtual sysdbg_ctrl_if v = cfg.ctrl_vif;
    sbx.chk_eq({v.dmactive, v.debug_req, v.ndmreset}, 0, "inactive after reset");
    activate();
    sbx.chk_eq(v.dmactive, 1, "dmactive");
    rd_chk(Dmstatus, 32'hC82, "dmstatus: version 2, authenticated, running", 32'hF8F);
    rd_chk(Hartinfo, 32'h0021_2380, "hartinfo");
    repeat (2) begin
      wr(Dmcontrol, Haltreq | Active);
      clk_n(4);
      poll(Dmstatus, 32'hF00, 32'h300, "all halted");
      rd_chk(Haltsum0, 1, "haltsum0");
      wr(Dmcontrol, Active);
      clk_n(4);
      sbx.chk_eq({v.debug_req, hart.halted}, 1, "stays halted without haltreq");
      wr(Dmcontrol, Resumereq | Active);
      poll(Dmstatus, 32'h3_0F00, 32'h3_0C00, "resumeack and running");
      rd_chk(Haltsum0, 0, "haltsum0 clear");
    end
    sbx.chk_eq(hart.n_resume, 2, "two resumes");
    wr(Dmcontrol, 0);
    clk_n(4);
    sbx.chk_eq(v.dmactive, 0, "DM off");
  endtask
endclass
