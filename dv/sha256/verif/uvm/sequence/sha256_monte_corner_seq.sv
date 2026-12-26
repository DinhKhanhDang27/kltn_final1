// File: sha256_monte_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// NIST CAVP Monte Carlo: 3 checkpoint đầu, mỗi checkpoint 1000 lần băm nối tiếp.
class sha256_monte_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_monte_corner_seq)
  function new(string name = "sha256_monte_corner_seq");
    super.new(name);
  endfunction

  task body();
    nist_vec v[$];
    bytes_t a, b, c, m;
    bit [255:0] d;
    load_rsp("SHA256Monte.rsp", "", 3, v);
    sbx.chk_eq(v.size(), 3, "checkpoints loaded");
    a = v[0].msg;
    b = a;
    c = a;
    foreach (v[i]) begin
      repeat (1000) begin
        m = {a, b, c};
        msg(m);
        drain();
        a = b;
        b = c;
        c = to_bytes(sbx.last_dg);
      end
      d = 0;
      foreach (v[i].md[k]) d = {d[247:0], v[i].md[k]};
      sbx.chk_eq(sbx.last_dg, d, $sformatf("checkpoint %0d", i));
      a = c;
      b = c;
    end
  endtask
endclass
