// File: sha256_raw_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// RAW nạp trạng thái, xen kẽ message thường (cờ RAW không dính), tlast sai vị trí.
class sha256_raw_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_raw_corner_seq)
  function new(string name = "sha256_raw_corner_seq");
    super.new(name);
  endfunction

  task body();
    raw_blk(rbytes(64), Load, {8{rnd()}});
    msg(str_bytes("abc"));
    raw_blk(rbytes(64));
    msg(rbytes(130));
    msg(rbytes(0));
    drain();
    sbx.chk_eq(sbx.n_proto, 0, "no protocol error yet");
    raw_blk(rbytes(64), Iv, 0, 8);
    drain();
    clk_n(3);
    sbx.chk_eq(sbx.n_proto, 2, "early and missing tlast");
    msg(str_bytes("abc"));
    drain();
  endtask
endclass
