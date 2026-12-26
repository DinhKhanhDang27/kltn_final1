// File: axi_xbar_burst_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst 4 và 16 beat; khi BurstEn = 0 thì SLVERR và không tới slave.
class axi_xbar_burst_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_burst_seq)
  function new(string name = "axi_xbar_burst_seq");
    super.new(name);
  endfunction

  task body();
    bit [1:0] exp = cfg.BurstEn ? 0 : 2;
    for (int s = 0; s < cfg.S; s++) begin
      wr_rd(s % cfg.M, (s << 24) | 32'h100, 3, exp);
      wr_rd(s % cfg.M, (s << 24) | 32'h200, 15, exp);
    end
    sb.chk_eq(sbx.n_slv, cfg.BurstEn ? 4 * cfg.S : 0, "bursts at slaves");
    wr_rd(0, 32'h40);
  endtask
endclass
