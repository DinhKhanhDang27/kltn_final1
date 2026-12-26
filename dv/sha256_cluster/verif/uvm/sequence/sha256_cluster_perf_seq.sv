// File: sha256_cluster_perf_seq.sv
// Tác giả: Phạm Chí Đạt
// Thông lượng frame VIDEO 64 đoạn từ nguồn liên tục: một lane 4225 clock mỗi đoạn, N lane tăng ít nhất 0,875 N lần.
class sha256_cluster_perf_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_perf_seq)
  function new(string name = "sha256_cluster_perf_seq");
    super.new(name);
  endfunction

  bytes_t frame;
  function bytes_t rand_frame();
    frame = rbytes(64 * 4096);
    return frame;
  endfunction

  task body();
    realtime t0;
    real cyc, base = 64.0 * 4225;
    wr(CTRL, 1);
    sbx.expect_msg(rand_frame(), 1, 1, 1, -1);
    t0 = $realtime;
    fork
      raw_send(frame, 1, 1, 1);
      pops(64);
    join
    cyc = ($realtime - t0) / 20ns;
    `uvm_info("PERF", $sformatf("cores=%0d cycles=%0.0f ratio=%0.3f", cfg.NumCores, cyc, base/cyc),
              UVM_LOW)
    if (cfg.InFifoDepth >= 1024)
      sb.chk(
          cfg.NumCores == 1 ? (cyc >= base * 0.99 && cyc <= base * 1.02) : base / cyc >= 0.875 * cfg.NumCores,
          $sformatf("speed-up %0.3f with %0d cores", base / cyc, cfg.NumCores));
  endtask
endclass
