// File: dmi_axi_ndmreset_seq.sv
// Tác giả: Phạm Chí Đạt
// ndmreset phát đúng một chu kỳ mỗi lần ghi, đọc lại là 0; dmactive = 0 thì không phát.
class dmi_axi_ndmreset_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_ndmreset_seq)
  function new(string name = "dmi_axi_ndmreset_seq");
    super.new(name);
  endfunction

  task body();
    wr(Dmcontrol, 3);
    clk_n(5);
    sbx.chk_eq(dmi.n_ndm, 1, "one-cycle pulse");
    rd_chk(Dmcontrol, 1, "ndmreset reads 0");
    wr(Dmcontrol, 3);
    wr(Dmcontrol, 2);
    clk_n(5);
    sbx.chk_eq(dmi.n_ndm, 2, "no pulse without dmactive");
  endtask
endclass
