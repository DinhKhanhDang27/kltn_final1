// File: sha256_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa message: về rảnh, không ra digest cũ, message sau đúng.
class sha256_reset_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_reset_corner_seq)
  function new(string name = "sha256_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    cfg.axis_vif.chk_en = 0;
    fork
      put(rbytes(400), 0);
      begin
        clk_n(150);
        cfg.ctrl_vif.do_reset(3);
      end
    join
    sbx.exp.delete();
    clk_n(200);
    cfg.axis_vif.chk_en = 1;
    sbx.chk_eq(sbx.n_res, 0, "no stale digest");
    sbx.chk_eq(cfg.ctrl_vif.busy, 0, "idle after reset");
    msg(str_bytes("abc"));
    msg(rbytes(100));
    drain();
  endtask
endclass
