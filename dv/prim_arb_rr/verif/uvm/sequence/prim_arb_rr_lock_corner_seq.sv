// File: prim_arb_rr_lock_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bên giữ khóa hạ yêu cầu: không ai được cấp tới khi hết khóa; khóa ngay sau reset.
class prim_arb_rr_lock_corner_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_lock_corner_seq)
  function new(string name = "prim_arb_rr_lock_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    cyc(all_req(), 1, 0, t);
    sbx.chk_eq(t.idx, cfg.N - 1, "lock right after reset selects N-1");
    cyc(all_req(), 0, 1, t);
    repeat (3) begin
      cyc(all_req() & ~(64'd1 << t.idx), 1, 1, t);
      sbx.chk(!t.vld || cfg.N == 1, "no grant while owner is not requesting");
      t.idx = sbx.last;
    end
    cyc(all_req(), 0, 1, t);
    sbx.chk(t.vld, "grant resumes after unlock");
    idle();
  endtask
endclass
