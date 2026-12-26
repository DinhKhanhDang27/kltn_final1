// File: dmi_axi_reg_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// dmactive = 0: ghi SBA không có tác dụng, không phát bus, tắt dmactive đưa SBA về reset.
class dmi_axi_reg_corner_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_reg_corner_seq)
  function new(string name = "dmi_axi_reg_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(Sbaddr, 32'h100);
    wr(Sbcs, RdOnAddr | AutoInc | RdOnData);
    wr(Sbdata, 32'h55);
    rd_chk(Sbaddr, 0, "sbaddress0 locked");
    rd_chk(Sbcs, SbcsRst, "sbcs locked");
    bus_chk(0, "no bus access while inactive");
    wr(Dmcontrol, 1);
    wr(Sbaddr, 32'h44);
    wr(Sbcs, AutoInc | Acc32);
    wr(Dmcontrol, 0);
    rd_chk(Sbaddr, 0, "SBA cleared by dmactive=0");
    rd_chk(Sbcs, SbcsRst, "sbcs cleared by dmactive=0");
  endtask
endclass
