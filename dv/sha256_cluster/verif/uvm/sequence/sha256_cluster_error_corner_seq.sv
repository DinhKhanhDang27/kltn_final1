// File: sha256_cluster_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Message lỗi (khóa trống, HMAC với VIDEO, mode 3, tkeep sai) cho đúng một kết quả lỗi, đúng thứ tự.
class sha256_cluster_error_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_error_corner_seq)
  function new(string name = "sha256_cluster_error_corner_seq");
    super.new(name);
  endfunction

  task bad(bit [31:0] frame, int unsigned n, bit [1:0] mode, bit hm, bit [1:0] slot, int beat);
    sbx.expect_err(frame, 6, mode, hm);
    raw_send(rbytes(n), frame, 6, mode, hm, slot, beat);
  endtask

  task body();
    wr(CTRL, 1);
    fork
      begin
        msg(rbytes(10), 1);
        bad(2, 3, 0, 1, 3, -1);
        bad(3, 6, 1, 1, 0, -1);
        msg(rbytes(5000), 4, 1);
        bad(5, 2, 3, 0, 0, -1);
        bad(6, 40, 0, 0, 0, 0);
        bad(7, 41, 0, 0, 0, 10);
        bad(8, 300, 0, 0, 0, 40);
        msg(rbytes(33), 9);
      end
      pops(10);
    join
    flags(EProto | EKey | EMode);
  endtask
endclass
