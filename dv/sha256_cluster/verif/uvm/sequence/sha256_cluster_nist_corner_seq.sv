// File: sha256_cluster_nist_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// NIST CAVP: 65 vector ShortMsg và 16 vector LongMsg qua AXIS.
class sha256_cluster_nist_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_nist_corner_seq)
  function new(string name = "sha256_cluster_nist_corner_seq");
    super.new(name);
  endfunction

  task body();
    nist_vec v[$], l[$];
    bit [255:0] d;
    load_rsp("SHA256ShortMsg.rsp", "", 1000, v);
    load_rsp("SHA256LongMsg.rsp", "", 16, l);
    sb.chk_eq(v.size() + l.size(), 81, "vectors loaded");
    foreach (l[i]) v.push_back(l[i]);
    wr(CTRL, 1);
    foreach (v[i]) begin
      msg(v[i].msg, i);
      d = 0;
      foreach (v[i].md[k]) d = {d[247:0], v[i].md[k]};
      sb.chk_eq(sbx.exp[0].dg, d, "model equals NIST digest");
      pop();
    end
  endtask
endclass
