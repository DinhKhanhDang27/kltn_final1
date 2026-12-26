// File: sha256_msg_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Phát message và chờ digest.
class sha256_msg_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(sha256_msg_base_seq)
  sha256_env        env_h;
  sha256_config     cfg;
  sha256_scoreboard sbx;

  function new(string name = "sha256_msg_base_seq");
    super.new(name);
  endfunction

  function void bind_env(sha256_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;

  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  typedef byte unsigned bytes_t[$];
  localparam bit [1:0] Cont = 0, Iv = 1, Load = 2;

  function bytes_t rbytes(int unsigned n);
    repeat (n) rbytes.push_back(rnd());
  endfunction

  task put(bytes_t m, bit [255:0] exp, bit [1:0] init = Iv, bit raw = 0, bit [255:0] st = 0,
           bit [7:0] off = 0, int bad_beat = -1, int last_beat = -1);
    axis_item t = axis_item::type_id::create("t");
    t.data = m;
    t.user = {st, off, raw, init};
    t.bad_keep_beat = bad_beat;
    t.last_beat = last_beat;
    sbx.exp.push_back(exp);
    env_h.cov_h.hit(m.size(), init, raw);
    start_item(t, -1, env_h.sqr);
    finish_item(t);
  endtask

  task msg(bytes_t m);
    put(m, sha256(m));
  endtask

  task drain(int unsigned max = 100000);
    int unsigned n = 0;
    while (sbx.exp.size() != 0 && n < max) begin
      clk_n(1);
      n++;
    end
    sbx.chk_eq(sbx.exp.size(), 0, "all digests received");
  endtask

  function bit [511:0] blk_of(bytes_t m);
    for (int i = 0; i < 64; i++) blk_of[511-8*i-:8] = m[i];
  endfunction

  // Block RAW: engine trả trạng thái chuỗi sau một block
  task raw_blk(bytes_t m, bit [1:0] init = Iv, bit [255:0] st = 0, int last_beat = -1);
    void'(sha256(m));  // khởi tạo bảng hằng của mô hình
    put(m, compress(init == Load ? st : iv, blk_of(m)), init, 1, st, 0, -1, last_beat);
  endtask
endclass
