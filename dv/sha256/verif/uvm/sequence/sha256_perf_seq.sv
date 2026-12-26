// File: sha256_perf_seq.sv
// Tác giả: Phạm Chí Đạt
// Thông lượng khi dữ liệu liên tục: 65 clock mỗi block (DoubleBuf = 1) hoặc 81 clock (DoubleBuf = 0).
class sha256_perf_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_perf_seq)
  function new(string name = "sha256_perf_seq");
    super.new(name);
  endfunction

  task body();
    real cyc[2];
    int unsigned nblk[2] = '{4, 20};
    realtime t0;
    foreach (nblk[i]) begin
      bytes_t m = rbytes(64 * nblk[i] - 9);
      clk_n(5);
      t0 = $realtime;
      msg(m);
      drain();
      cyc[i] = (sbx.t_res - t0) / 20ns;
    end
    sbx.chk_eq(int'((cyc[1] - cyc[0]) / 16.0), cfg.DoubleBuf ? 65 : 81, "clocks per block");
    `uvm_info("PERF", $sformatf("%0.2f clocks per block", (cyc[1] - cyc[0]) / 16.0), UVM_LOW)
  endtask
endclass
