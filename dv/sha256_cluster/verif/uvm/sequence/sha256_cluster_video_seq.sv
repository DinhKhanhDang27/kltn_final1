// File: sha256_cluster_video_seq.sv
// Tác giả: Phạm Chí Đạt
// Chế độ VIDEO: frame 3 đoạn, đoạn cuối ngắn, header SVPL và chỉ số đoạn đúng.
class sha256_cluster_video_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_video_seq)
  function new(string name = "sha256_cluster_video_seq");
    super.new(name);
  endfunction

  task body();
    wr(CTRL, 1);
    fork
      begin
        msg(rbytes(4096 * 2 + 100), 1, 1);
        msg(rbytes(300), 2, 2);
      end
      pops(4);
    join
  endtask
endclass
