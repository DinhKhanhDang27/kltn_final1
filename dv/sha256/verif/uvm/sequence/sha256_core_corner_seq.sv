// File: sha256_core_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lõi nén: trạng thái nạp tùy ý, chuỗi block nối tiếp, nghỉ ngẫu nhiên giữa các block.
class sha256_core_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_core_corner_seq)
  function new(string name = "sha256_core_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [255:0] st, d, ref_st;
    bit [511:0] b;
    void'(sha256(rbytes(1)));
    repeat (30) begin
      for (int i = 0; i < 16; i++) b[32*i+:32] = rnd();
      for (int i = 0; i < 8; i++) st[32*i+:32] = rnd();
      core_blk(b, Load, st, d);
      ref_st = compress(st, b);
      sbx.chk_eq(d, ref_st, "loaded state");
      clk_n(rnd_range(0, 5));
      core_blk(~b, Cont, 0, d);
      ref_st = compress(ref_st, ~b);
      sbx.chk_eq(d, ref_st, "chained block");
    end
    core_blk('1, Load, '1, d);
    sbx.chk_eq(d, compress('1, '1), "all ones");
  endtask
endclass
