// File: sha256_cluster_key_reload_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nạp khóa khi HMAC đang chạy: message trước dùng khóa cũ, trong lúc nạp báo lỗi, sau đó khóa mới.
class sha256_cluster_key_reload_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_key_reload_corner_seq)
  function new(string name = "sha256_cluster_key_reload_corner_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t a = rbytes(30), b = rbytes(40), m[20];
    bit [31:0] d, dg0;
    int unsigned cls = 0, seen_err = 0, c;
    wr(CTRL, 1);
    load_key(0, a, 0);
    foreach (m[i]) m[i] = rbytes(i < 4 ? 200 : 20 + i);
    wr(KEY_LEN, 40);
    for (int i = 0; i < 16; i++) wr(KEY_DATA, i < 10 ? {b[4*i], b[4*i+1], b[4*i+2], b[4*i+3]} : 0);
    for (int i = 0; i < 4; i++) raw_send(m[i], i, 1, 0, 1, 0);
    wr(KEY_CMD, 1);
    fork
      for (int i = 4; i < 20; i++) raw_send(m[i], i, 1, 0, 1, 0);
      for (int i = 0; i < 20; i++) begin
        poll(RES_META, 32'h8000_0000, 32'h8000_0000, 5000, "result available");
        rd_chk(RES_FRAME_ID, i, "result order");
        rd(RES_DIGEST0, dg0);
        c = dg0 == 0 ? 1 :
            dg0 == 32'(hmac(a, m[i]) >> 224) ? 0 : dg0 == 32'(hmac(b, m[i]) >> 224) ? 2 : 9;
        sb.chk(c >= cls && c != 9 && (i >= 4 || c == 0), $sformatf(
               "message %0d uses key class %0d", i, c));
        cls = c;
        seen_err += (c == 1);
      end
    join
    sb.chk(seen_err > 0, "message during key load reports error");
    flags(EKey);
  endtask
endclass
