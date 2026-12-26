// File: sha256_hmac_seq.sv
// Tác giả: Phạm Chí Đạt
// HMAC RFC 4231 case 1, 2 dùng block RAW và nạp trạng thái.
class sha256_hmac_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_hmac_seq)
  function new(string name = "sha256_hmac_seq");
    super.new(name);
  endfunction

  task body();
    bit [255:0] mac;
    bytes_t k;
    repeat (20) k.push_back(8'h0B);
    hmac_seq(k, str_bytes("Hi There"), mac);
    sbx.chk_eq(mac, 256'hb0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7,
               "RFC 4231 case 1");
    hmac_seq(str_bytes("Jefe"), str_bytes("what do ya want for nothing?"), mac);
    sbx.chk_eq(mac, 256'h5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843,
               "RFC 4231 case 2");
  endtask
endclass
