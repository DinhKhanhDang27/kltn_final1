// File: sha256_nist_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// 64 vector NIST CAVP SHA256LongMsg, tới 6400 byte.
class sha256_nist_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_nist_corner_seq)
  function new(string name = "sha256_nist_corner_seq");
    super.new(name);
  endfunction

  task body();
    nist_vec v[$];
    bit [255:0] d;
    load_rsp("SHA256LongMsg.rsp", "", 1000, v);
    sbx.chk_eq(v.size(), 64, "vectors loaded");
    foreach (v[i]) begin
      d = 0;
      foreach (v[i].md[k]) d = {d[247:0], v[i].md[k]};
      put(v[i].msg, d);
    end
    drain();
  endtask
endclass
