// File: axi_xbar_single_seq.sv
// Tác giả: Phạm Chí Đạt
// Giao dịch đơn từ mọi master tới mọi slave, đọc lại đúng.
class axi_xbar_single_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_single_seq)
  function new(string name = "axi_xbar_single_seq");
    super.new(name);
  endfunction

  task body();
    for (int m = 0; m < cfg.M; m++)
      for (int s = 0; s < cfg.S; s++) wr_rd(m, (s << 24) | (m << 8) | 32'h4);
    sb.chk_eq(sbx.n_slv, 2 * cfg.M * cfg.S, "transactions at slaves");
  endtask
endclass
