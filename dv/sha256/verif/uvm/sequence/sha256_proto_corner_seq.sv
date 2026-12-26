// File: sha256_proto_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// tkeep thiếu ở beat không cuối: proto_err đúng một xung, message sau vẫn đúng.
class sha256_proto_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_proto_corner_seq)
  function new(string name = "sha256_proto_corner_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t m = rbytes(20), bad;
    // beat 0 có tkeep = 0111: digest không quy định, chỉ kiểm cờ
    env_h.drv.valid_pct = 100;
    put(m, 0, Iv, 0, 0, 0, 0);
    void'(sbx.exp.pop_back());
    sbx.exp.push_back(sha256(m));
    drain();
    clk_n(3);
    sbx.chk_eq(sbx.n_proto, 1, "one error pulse");
    msg(rbytes(77));
    drain();
    sbx.chk_eq(sbx.n_proto, 1, "no further error");
  endtask
endclass
