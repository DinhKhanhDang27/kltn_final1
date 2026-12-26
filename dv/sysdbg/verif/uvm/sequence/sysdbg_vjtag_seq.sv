// File: sysdbg_vjtag_seq.sv
// Tác giả: Phạm Chí Đạt
// Quét qua bộ bọc sld_virtual_jtag: IDCODE, BYPASS, DTMCS, ghi và đọc DMI.
class sysdbg_vjtag_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_vjtag_seq)
  function new(string name = "sysdbg_vjtag_seq");
    super.new(name);
  endfunction

  task body();
    bit [63:0] d;
    clk_n(20);
    scan(0, 8'hB6, 9, d);
    sbx.chk_eq(d, 9'h16C, "BYPASS");
    scan(1, 0, 32, d);
    sbx.chk_eq(d, 32'h15D1_7DB3, "IDCODE");
    dmistat(0);
    dmi_wr(7'h1B, 32'hC001_D00D);
    dmi_rd_chk(7'h1B, 32'hC001_D00D);
    dmi_rd_chk(7'h22, env_h.dm_h.mem[7'h22]);
  endtask
endclass
