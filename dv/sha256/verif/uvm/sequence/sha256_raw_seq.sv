// File: sha256_raw_seq.sv
// Tác giả: Phạm Chí Đạt
// Block RAW từ IV: kết quả là trạng thái chuỗi, không padding.
class sha256_raw_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_raw_seq)
  function new(string name = "sha256_raw_seq");
    super.new(name);
  endfunction

  task body();
    repeat (8) raw_blk(rbytes(64));
    drain();
    sbx.chk_eq(sbx.n_proto, 0, "no protocol error");
  endtask
endclass
