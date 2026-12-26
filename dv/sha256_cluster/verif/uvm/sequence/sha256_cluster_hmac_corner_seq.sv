// File: sha256_cluster_hmac_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// NIST CAVP HMAC [L=32]: 38 vector; rồi HMAC nhiều slot xen kẽ FILE.
class sha256_cluster_hmac_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_hmac_corner_seq)
  function new(string name = "sha256_cluster_hmac_corner_seq");
    super.new(name);
  endfunction

  task body();
    nist_vec v [$];
    bytes_t  k;
    load_rsp("HMAC.rsp", "[L=32]", 225, v);
    sb.chk_eq(v.size(), 225, "vectors loaded");
    wr(CTRL, 1);
    for (int i = 0; i < v.size(); i += 6) begin
      k = v[i].key;
      if (k.size() > 64) k = to_bytes(sha256(k));
      load_key(2'(i), k);
      msg(v[i].msg, i, 0, int'(i % 4));
      foreach (v[i].md[b])
      sb.chk_eq(sbx.exp[0].dg[255-8*b-:8], v[i].md[b], "model equals NIST MAC");
      pop();
    end
    fork
      for (int i = 0; i < 16; i++)
      msg(rbytes(rnd_range(0, 200)), i, 0, i % 3 == 2 ? -1 : (i % 2) * 2);
      pops(16);
    join
  endtask
endclass
