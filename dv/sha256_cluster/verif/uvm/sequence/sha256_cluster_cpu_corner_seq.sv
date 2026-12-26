// File: sha256_cluster_cpu_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Đường CPU: ghi khi FIFO đầy, last_keep > 4, thiếu sof, đổi nguồn ở ranh giới message.
class sha256_cluster_cpu_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_cpu_corner_seq)
  function new(string name = "sha256_cluster_cpu_corner_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t m = rbytes(4 * cfg.CpuFifoDepth);
    wr(CTRL, 2);
    cpu_msg(m, 5);
    rd_chk(CPU_FIFO_LVL, 0, "CPU FIFO full");
    wr(CPU_DATA, 32'hDEAD_BEEF);
    flags(ECpu);
    wr(CTRL, 3);
    pop();
    wr(CPU_MSG_ID, 6);
    wr(CPU_MSG_CTRL, 32'h0003_0503);
    wr(CPU_DATA, 32'h1122_3344);
    sbx.expect_err(6, 3, 0, 0);
    pop();
    flags(EProto);
    wr(CPU_MSG_CTRL, 32'h0003_0402);
    wr(CPU_DATA, 32'h5566_7788);
    clk_n(20);
    flags(EProto);
    rd_chk(RES_META, 0, "word without sof gives no result", 32'h8000_0000);
    cpu_msg(rbytes(12), 7);
    pop();
    wr(CTRL, 1);
    msg(rbytes(90), 8);
    pop();
  endtask
endclass
