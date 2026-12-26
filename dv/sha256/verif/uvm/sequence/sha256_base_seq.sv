// File: sha256_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: gửi message, block RAW, HMAC qua engine; nén một block qua core.
class sha256_base_seq extends sha256_msg_base_seq;
  `uvm_object_utils(sha256_base_seq)
  function new(string name = "sha256_base_seq");
    super.new(name);
  endfunction

  // HMAC đúng cách keyring làm: hai block RAW rồi hai message nạp trạng thái
  task hmac_seq(bytes_t key, bytes_t m, output bit [255:0] mac);
    bytes_t k = key, ip, op;
    bit [255:0] si, so;
    byte unsigned b;
    if (key.size() > 64)
      k = to_bytes(sha256(key));  // xsim trả hàng đợi rỗng nếu dùng ? : trên queue
    for (int i = 0; i < 64; i++) begin
      b = i < k.size() ? k[i] : 8'h00;   // gán qua biến 8 bit: xsim tính sai biểu thức rộng hơn trong push_back
      ip.push_back(b ^ 8'h36);
      op.push_back(b ^ 8'h5C);
    end
    raw_blk(ip);
    drain();
    si = sbx.last_dg;
    raw_blk(op);
    drain();
    so = sbx.last_dg;
    put(m, hash_from(si, m, 64), Load, 0, si, 64);
    drain();
    put(to_bytes(sbx.last_dg), hmac(key, m), Load, 0, so, 64);
    drain();
    mac = sbx.last_dg;
  endtask

  task core_blk(bit [511:0] b, bit [1:0] init, bit [255:0] st, output bit [255:0] dg);
    virtual sha256_ctrl_if v = cfg.ctrl_vif;
    v.blk_valid <= 1;
    v.blk_data  <= b;
    v.blk_init  <= init;
    v.blk_state <= st;
    do @(posedge v.clk); while (!v.blk_ready);
    v.blk_valid <= 0;
    do @(posedge v.clk); while (!v.dg_valid);
    dg = v.dg;
  endtask
endclass
