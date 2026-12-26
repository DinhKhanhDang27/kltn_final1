// File: axi_xbar_decode_seq.sv
// Tác giả: Phạm Chí Đạt
// Word đầu và word cuối của từng vùng tới đúng slave.
class axi_xbar_decode_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_decode_seq)
  function new(string name = "axi_xbar_decode_seq");
    super.new(name);
  endfunction

  task body();
    for (int s = 0; s < cfg.S; s++) begin
      bit [31:0] base = s << 24;
      wr_rd(0, base);
      wr_rd(cfg.M - 1, base + 32'h00FF_FFFC);
      sb.chk_eq(env_h.slv_h[s].drv.n_wr, 2, "writes reached this slave");
      sb.chk_eq(env_h.slv_h[s].drv.n_rd, 2, "reads reached this slave");
    end
  endtask
endclass
