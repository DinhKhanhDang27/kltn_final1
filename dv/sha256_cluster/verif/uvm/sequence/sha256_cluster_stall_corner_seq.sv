// File: sha256_cluster_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nguồn nghỉ ngẫu nhiên, không đọc cho tới khi FIFO kết quả đầy: không mất, đúng thứ tự.
class sha256_cluster_stall_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_stall_corner_seq)
  function new(string name = "sha256_cluster_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n = cfg.ResFifoDepth + 3 * cfg.NumCores + 6;
    bit [31:0] d;
    env_h.axis_h.valid_pct = 70;
    wr(CTRL, 1);
    load_key(0, rbytes(33));
    fork
      for (int unsigned i = 0; i < n; i++)
      msg(rbytes(rnd_range(0, 300)), i, 0, rnd_pct(30) ? 0 : -1);
      begin
        poll(STATUS, 32'h2_0000, 32'h2_0000, 30000, "result FIFO becomes full");
        clk_n(1500);
        repeat (n) begin
          pop();
          clk_n(rnd_range(0, 200));
        end
      end
    join
  endtask
endclass
