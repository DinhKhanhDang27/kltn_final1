// File: sha256_cluster_file_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi độ dài 0 tới 130 byte gửi dồn, rồi message lớn hơn FIFO vào.
class sha256_cluster_file_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_file_corner_seq)
  function new(string name = "sha256_cluster_file_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    fork
      begin
        for (int unsigned n = 0; n <= 130; n++) msg(rbytes(n), n);
        msg(rbytes(6001), 131);
      end
      begin
        wait (sbx.exp.size() != 0);
        pops(132);
      end
    join
  endtask
endclass
