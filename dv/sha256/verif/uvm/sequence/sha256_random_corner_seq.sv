// File: sha256_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// 200 message ngẫu nhiên, nguồn nghỉ và bên nhận nghỉ ngẫu nhiên.
class sha256_random_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_random_corner_seq)
  function new(string name = "sha256_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    env_h.drv.valid_pct = 70;
    cfg.ctrl_vif.ready_pct = 40;
    repeat (200) msg(rbytes(rnd_range(0, 300)));
    drain();
  endtask
endclass
