// File: sha256_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bên nhận chặn 500 clock khi gửi dồn nhiều message: không mất, không ghi đè digest.
class sha256_stall_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_stall_corner_seq)
  function new(string name = "sha256_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n[8] = '{3, 70, 0, 130, 10, 64, 55, 1};
    cfg.ctrl_vif.ready_pct = 0;
    clk_n(2);
    fork
      foreach (n[i]) msg(rbytes(n[i]));
      begin
        clk_n(500);
        sbx.chk_eq(sbx.n_res, 0, "nothing taken while blocked");
        cfg.ctrl_vif.ready_pct = 100;
      end
    join
    drain();
  endtask
endclass
