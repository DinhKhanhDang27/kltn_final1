// File: sha256_cluster_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: gửi message qua AXIS hoặc thanh ghi CPU, nạp khóa, lấy và so kết quả.
class sha256_cluster_base_seq extends sha256_cluster_msg_base_seq;
  `uvm_object_utils(sha256_cluster_base_seq)
  function new(string name = "sha256_cluster_base_seq");
    super.new(name);
  endfunction

  // Lấy một kết quả và so với đầu hàng đợi mong đợi
  task pop(int unsigned max_wait = 20000);
    bit [31:0] d = 0;
    cl_res e;
    for (int unsigned i = 0; i < max_wait; i++) begin
      rd(RES_META, d);
      if (d[31]) break;
      clk_n(8);
    end
    sb.chk(d[31], "result available");
    wait (sbx.exp.size() != 0);
    e = sbx.exp.pop_front();
    sb.chk_eq(d, e.meta, $sformatf("RES_META of frame %0d", e.frame));
    rd_chk(RES_FRAME_ID, e.frame, "RES_FRAME_ID");
    if (!e.any_len) rd_chk(RES_LEN, e.len, "RES_LEN");
    if (!e.any_len) rd_chk(RES_CHUNK, e.chunk, "RES_CHUNK");
    for (int i = 0; i < 8; i++)
      rd_chk(RES_DIGEST0 + 4 * i, e.dg[255-32*i-:32], $sformatf("RES_DIGEST%0d", i));
  endtask

  task pops(int unsigned n);
    repeat (n) pop();
  endtask

  task load_key(bit [1:0] slot, bytes_t k, bit garbage = 1);
    bit [31:0] w;
    wr(KEY_SEL, slot);
    wr(KEY_LEN, k.size());
    for (int i = 0; i < 16; i++) begin
      for (int b = 0; b < 4; b++)
      w[31-8*b-:8] = 4 * i + b < k.size() ? k[4*i+b] : garbage ? rnd() : 0;
      wr(KEY_DATA, w);
    end
    key_cmd(slot, k);
  endtask

  task key_cmd(bit [1:0] slot, bytes_t k);
    wr(KEY_CMD, 1);
    poll(KEY_STATUS, 32'h100, 0, 1000, "keyring idle");
    rd_chk(KEY_STATUS, 1 << slot, "slot valid", 1 << slot);
    sbx.key[slot] = k;
    sbx.n_blocks += 2;
  endtask

  task flags(bit [3:0] exp);
    rd_chk(ERR_FLAGS, exp, "ERR_FLAGS");
    wr(ERR_FLAGS, 15);
    rd_chk(ERR_FLAGS, 0, "ERR_FLAGS cleared");
  endtask
endclass
