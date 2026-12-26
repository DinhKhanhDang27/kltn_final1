// File: sha256_cluster_cpu_seq.sv
// Tác giả: Phạm Chí Đạt
// Đường CPU: FILE, VIDEO, HMAC và rỗng cho kết quả như AXIS.
class sha256_cluster_cpu_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_cpu_seq)
  function new(string name = "sha256_cluster_cpu_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 3);
    load_key(2, rbytes(30));
    cpu_msg(rbytes(37), 1);
    pop();
    cpu_msg(rbytes(0), 2);
    pop();
    cpu_msg(rbytes(64), 3, 0, 2);
    pop();
    fork
      cpu_msg(rbytes(4100), 4, 1);
      pops(2);
    join
    rd_chk(ERR_FLAGS, 0, "no error");
  endtask
endclass
