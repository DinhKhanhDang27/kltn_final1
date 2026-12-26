// File: sha256_cluster_file_seq.sv
// Tác giả: Phạm Chí Đạt
// Chế độ FILE qua AXIS: "abc" và các độ dài quanh biên block.
class sha256_cluster_file_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_file_seq)
  function new(string name = "sha256_cluster_file_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n[7] = '{0, 1, 55, 56, 64, 119, 1000};
    rd_chk(ID, 32'h5348_4132, "ID");
    rd_chk(CFG, cfg.NumCores, "NumCores", 32'hFF);
    wr(CTRL, 1);
    msg(str_bytes("abc"), 1);
    sb.chk_eq(sbx.exp[0].dg, 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad,
              "model on NIST abc");
    pop();
    foreach (n[i]) begin
      msg(rbytes(n[i]), i + 2);
      pop();
    end
    rd_chk(ERR_FLAGS, 0, "no error");
  endtask
endclass
