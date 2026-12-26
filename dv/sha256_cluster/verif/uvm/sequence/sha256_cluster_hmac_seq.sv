// File: sha256_cluster_hmac_seq.sv
// Tác giả: Phạm Chí Đạt
// HMAC RFC 4231 case 1, 2 và khóa dài đã băm trước (case 6).
class sha256_cluster_hmac_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_hmac_seq)
  function new(string name = "sha256_cluster_hmac_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t k1, k6;
    repeat (20) k1.push_back(8'h0B);
    repeat (131) k6.push_back(8'hAA);
    wr(CTRL, 1);
    load_key(0, k1);
    load_key(1, str_bytes("Jefe"));
    load_key(3, to_bytes(sha256(k6)));
    msg(str_bytes("Hi There"), 1, 0, 0);
    sb.chk_eq(sbx.exp[0].dg, 256'hb0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7,
              "RFC 4231 case 1");
    pop();
    msg(str_bytes("what do ya want for nothing?"), 2, 0, 1);
    sb.chk_eq(sbx.exp[0].dg, 256'h5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843,
              "RFC 4231 case 2");
    pop();
    msg(str_bytes("Test Using Larger Than Block-Size Key - Hash Key First"), 3, 0, 3);
    sb.chk_eq(sbx.exp[0].dg, 256'h60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54,
              "RFC 4231 case 6");
    pop();
  endtask
endclass
