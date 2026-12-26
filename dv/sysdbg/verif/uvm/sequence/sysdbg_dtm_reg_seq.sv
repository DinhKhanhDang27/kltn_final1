// File: sysdbg_dtm_reg_seq.sv
// Tác giả: Phạm Chí Đạt
// IDCODE, DTMCS và BYPASS của DTM.
class sysdbg_dtm_reg_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_dtm_reg_seq)
  function new(string name = "sysdbg_dtm_reg_seq");
    super.new(name);
  endfunction

  task body();
    bit [63:0] d;
    repeat (2) begin
      scan(1, 32'hFFFF_FFFF, 32, d);
      sbx.chk_eq(d, 32'h15D1_7DB3, "IDCODE");
      dtmcs(0, d);
      sbx.chk_eq(d, 32'h1001 | (cfg.Abits << 4), "DTMCS");
    end
    scan(31, 8'hB6, 9, d);
    sbx.chk_eq(d, 9'h16C, "BYPASS delays one bit");
  endtask
endclass
