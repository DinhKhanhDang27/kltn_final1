// File: prim_arb_rr_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa lúc đang phân xử: con trỏ ưu tiên về bên 0.
class prim_arb_rr_reset_corner_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_reset_corner_seq)
  function new(string name = "prim_arb_rr_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    repeat (cfg.N / 2 + 1) cyc(all_req(), 0, 1, t);
    idle();
    cfg.ctrl_vif.do_reset(2);
    sbx.model_reset();
    @(posedge cfg.ctrl_vif.clk);
    cyc(all_req(), 0, 0, t);
    sbx.chk_eq(t.idx, 0, "first grant after mid-traffic reset");
    idle();
  endtask
endclass
