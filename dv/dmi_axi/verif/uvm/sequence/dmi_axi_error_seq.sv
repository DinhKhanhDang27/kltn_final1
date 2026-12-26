// File: dmi_axi_error_seq.sv
// Tác giả: Phạm Chí Đạt
// DECERR cho sberror 2, SLVERR cho 7, lệch địa chỉ 3, sai cỡ 4.
class dmi_axi_error_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_error_seq)
  function new(string name = "dmi_axi_error_seq");
    super.new(name);
  endfunction

  task body();
    mem.err_resp[32'h200>>2] = 3;
    mem.err_resp[32'h204>>2] = 2;
    wr(Dmcontrol, 1);
    wr(Sbaddr, 32'h200);
    wr(Sbdata, 1);
    err_chk(2, 0, "DECERR");
    wr(Sbcs, Acc32 | 32'h7000);
    wr(Sbaddr, 32'h204);
    wr(Sbdata, 1);
    err_chk(7, 0, "SLVERR");
    wr(Sbcs, Acc32 | 32'h7000);
    wr(Sbaddr, 32'h206);
    wr(Sbdata, 1);
    err_chk(3, 0, "misaligned");
    wr(Sbcs, 32'h7000 | (1 << 17));
    wr(Sbaddr, 32'h208);
    wr(Sbdata, 1);
    err_chk(4, 0, "bad size");
    bus_chk(2, "no bus access for bad address or size");
  endtask
endclass
