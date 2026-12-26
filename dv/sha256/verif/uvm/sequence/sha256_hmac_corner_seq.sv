// File: sha256_hmac_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// HMAC: khóa dài hơn block (RFC 4231 case 6) và 40 vector NIST CAVP HMAC [L=32], MAC cắt theo Tlen.
class sha256_hmac_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_hmac_corner_seq)
  function new(string name = "sha256_hmac_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [255:0] mac;
    bytes_t k;
    nist_vec v[$];
    repeat (131) k.push_back(8'hAA);
    hmac_seq(k, str_bytes("Test Using Larger Than Block-Size Key - Hash Key First"), mac);
    sbx.chk_eq(mac, 256'h60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54,
               "RFC 4231 case 6");
    load_rsp("HMAC.rsp", "[L=32]", 225, v);
    sbx.chk_eq(v.size(), 225, "vectors loaded");
    for (int i = 0; i < v.size(); i += 6) begin
      hmac_seq(v[i].key, v[i].msg, mac);
      foreach (v[i].md[b])
      sbx.chk_eq(mac[255-8*b-:8], v[i].md[b], $sformatf("CAVP HMAC %0d byte %0d", i, b));
    end
  endtask
endclass
