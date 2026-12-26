// File: dmi_axi_reg_seq.sv
// Tác giả: Phạm Chí Đạt
// Giá trị sau reset, dmactive, địa chỉ khác đọc 0.
class dmi_axi_reg_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_reg_seq)
  function new(string name = "dmi_axi_reg_seq");
    super.new(name);
  endfunction

  task body();
    rd_chk(Dmcontrol, 0, "dmcontrol reset");
    rd_chk(Dmstatus, 32'h82, "dmstatus");
    rd_chk(Sbcs, SbcsRst, "sbcs reset");
    rd_chk(7'h04, 0, "other address reads 0");
    rd_chk(7'h7F, 0, "last address reads 0");
    wr(Dmcontrol, 1);
    rd_chk(Dmcontrol, 1, "dmactive set");
    wr(Sbaddr, 32'h1234_5678);
    rd_chk(Sbaddr, 32'h1234_5678, "sbaddress0 readback");
    dmi.resp_delay = 5;
    rd_chk(Dmstatus, 32'h82, "slow response");
  endtask
endclass
