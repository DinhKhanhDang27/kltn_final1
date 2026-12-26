// File: sha256_cluster_soft_rst_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// soft_rst khi frame đang chạy: xóa kết quả, cờ, bộ đếm; giữ khóa và cấu hình; chạy tiếp ngay.
class sha256_cluster_soft_rst_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_soft_rst_corner_seq)
  function new(string name = "sha256_cluster_soft_rst_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    load_key(0, rbytes(25));
    raw_send(rbytes(10), 1, 1, 0);
    raw_send(rbytes(1), 2, 1, 0, 1, 3);
    clk_n(300);
    fork
      raw_send(rbytes(12000), 3, 1, 1);
      begin
        clk_n(700);
        wr(CTRL, 5);
      end
    join
    clk_n(200);
    rd_chk(RES_META, 0, "results cleared", 32'h8000_0000);
    rd_chk(ERR_FLAGS, 0, "flags cleared");
    rd_chk(PERF_BLOCKS, 0, "counter cleared");
    rd_chk(STATUS, 32'h1_0000, "idle");
    rd_chk(KEY_STATUS, 1, "keyring kept");
    rd_chk(CTRL, 1, "configuration kept");
    msg(rbytes(77), 4, 0, 0);
    pop();
    fork
      msg(rbytes(4200), 5, 1);
      pops(2);
    join
    wr(KEY_SEL, 3);
    wr(KEY_LEN, 5);
    wr(KEY_CMD, 1);
    wr(CTRL, 5);
    clk_n(50);
    rd_chk(KEY_STATUS, 1, "load aborted");
  endtask
endclass
