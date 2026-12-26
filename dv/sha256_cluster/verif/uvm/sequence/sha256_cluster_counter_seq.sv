// File: sha256_cluster_counter_seq.sv
// Tác giả: Phạm Chí Đạt
// PERF_BLOCKS đếm đủ block kể cả khóa và HMAC; PERF_CYCLES đứng khi rảnh; soft_rst xóa.
class sha256_cluster_counter_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_counter_seq)
  function new(string name = "sha256_cluster_counter_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] c, c2;
    int unsigned n[4] = '{0, 55, 56, 200};
    wr(CTRL, 1);
    load_key(1, rbytes(16));
    foreach (n[i]) begin
      msg(rbytes(n[i]), i, 0, i == 3 ? 1 : -1);
      pop();
    end
    fork
      msg(rbytes(4096 + 40), 9, 1);
      pops(2);
    join
    clk_n(100);
    rd_chk(PERF_BLOCKS, sbx.n_blocks, "PERF_BLOCKS");
    rd(PERF_CYCLES, c);
    clk_n(200);
    rd(PERF_CYCLES, c2);
    sb.chk_eq(c2, c, "PERF_CYCLES stops when idle");
    sb.chk(c >= 65 * sbx.n_blocks / cfg.NumCores, "PERF_CYCLES plausible");
    wr(CTRL, 5);
    clk_n(5);
    rd_chk(PERF_CYCLES, 0, "PERF_CYCLES cleared");
  endtask
endclass
