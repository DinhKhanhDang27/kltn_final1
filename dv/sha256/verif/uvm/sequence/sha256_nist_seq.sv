// File: sha256_nist_seq.sv
// Tác giả: Phạm Chí Đạt
// 65 vector NIST CAVP SHA256ShortMsg qua engine.
class sha256_nist_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_nist_seq)
  function new(string name = "sha256_nist_seq");
    super.new(name);
  endfunction

  function bit [255:0] to_dg(bytes_t b);
    foreach (b[i]) to_dg = {to_dg[247:0], b[i]};
  endfunction

  task body();
    nist_vec v[$];
    load_rsp("SHA256ShortMsg.rsp", "", 1000, v);
    sbx.chk_eq(v.size(), 65, "vectors loaded");
    foreach (v[i]) put(v[i].msg, to_dg(v[i].md));
    drain();
  endtask
endclass
