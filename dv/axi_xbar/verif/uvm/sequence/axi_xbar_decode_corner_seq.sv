// File: axi_xbar_decode_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Địa chỉ trống ngay sau vùng cuối và địa chỉ lớn nhất: DECERR đủ beat, không tới slave nào.
class axi_xbar_decode_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_decode_corner_seq)
  function new(string name = "axi_xbar_decode_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a[3];
    a = '{cfg.S << 24, 32'h8000_0000, 32'hFFFF_FFFC};
    foreach (a[i]) begin
      for (int m = 0; m < cfg.M; m++) wr_rd(m, a[i], 0, 3);
      if (cfg.BurstEn) wr_rd(0, a[i] & 32'hFFFF_F000, 7, 3);
    end
    sb.chk_eq(sbx.n_slv, 0, "nothing reached a slave");
    wr_rd(0, 32'h10);
  endtask
endclass
