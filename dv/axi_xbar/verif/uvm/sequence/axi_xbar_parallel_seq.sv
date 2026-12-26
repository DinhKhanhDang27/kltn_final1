// File: axi_xbar_parallel_seq.sv
// Tác giả: Phạm Chí Đạt
// Mỗi master một slave riêng, chạy đồng thời, đọc lại đúng.
class axi_xbar_parallel_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_parallel_seq)
  function new(string name = "axi_xbar_parallel_seq");
    super.new(name);
  endfunction

  task body();
    for (int m = 0; m < cfg.M; m++) begin
      automatic int k = m;
      fork
        for (int i = 0; i < 8; i++) wr_rd(k, ((k % cfg.S) << 24) | (k << 8) | (4 * i));
      join_none
    end
    wait fork;
    sb.chk_eq(sbx.n_slv, 16 * cfg.M, "transactions at slaves");
  endtask
endclass
