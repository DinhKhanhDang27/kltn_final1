// File: sha256_cluster_video_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Frame chia hết 4096, rỗng, 1 byte, số đoạn lẻ so với số lane, xen FILE.
class sha256_cluster_video_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_video_corner_seq)
  function new(string name = "sha256_cluster_video_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    fork
      begin
        msg(rbytes(4096), 1, 1);
        msg(rbytes(0), 2, 1);
        msg(rbytes(8192), 3, 2);
        msg(rbytes(10), 4);
        msg(rbytes(4096 * 4 + 1), 5, 1);
        msg(rbytes(1), 6, 1);
      end
      pops(11);
    join
  endtask
endclass
