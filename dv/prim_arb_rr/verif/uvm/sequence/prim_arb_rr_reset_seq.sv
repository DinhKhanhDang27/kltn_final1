// File: prim_arb_rr_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Sau reset không yêu cầu thì không cấp; yêu cầu đầu tiên bắt đầu từ bên 0.
class prim_arb_rr_reset_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_reset_seq)
  function new(string name = "prim_arb_rr_reset_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    idle();
    cyc(all_req(), 0, 0, t);
    sbx.chk_eq(t.idx, 0, "first grant after reset");
    sbx.chk(t.vld, "grant when all request");
    idle();
  endtask
endclass
