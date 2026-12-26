// File: dmi_axi_sba_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi rồi đọc bộ nhớ qua SBA.
class dmi_axi_sba_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_sba_seq)
  function new(string name = "dmi_axi_sba_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    wr(Dmcontrol, 1);
    for (int i = 0; i < 8; i++) begin
      d = rnd();
      wr(Sbcs, Acc32);
      wr(Sbaddr, 32'h3000_0000 + 4 * i);
      wr(Sbdata, d);
      idle();
      sbx.chk_eq(sbx.last, {1'b1, 32'h3000_0000 + 4 * i}, "bus write address");
      sbx.chk_eq(mem.peek(32'h3000_0000 + 4 * i), d, "memory content");
      wr(Sbcs, RdOnAddr | Acc32);
      wr(Sbaddr, 32'h3000_0000 + 4 * i);
      idle();
      rd_chk(Sbdata, d, "sbdata0");
    end
    bus_chk(16, "one bus access per request");
  endtask
endclass
