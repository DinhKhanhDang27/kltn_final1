// File: prim_arb_rr_lock_seq.sv
// Tác giả: Phạm Chí Đạt
// lock_i giữ quyền cho bên thắng gần nhất dù mọi bên khác yêu cầu.
class prim_arb_rr_lock_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_lock_seq)
  function new(string name = "prim_arb_rr_lock_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    int unsigned owner;
    cyc(all_req(), 0, 1, t);
    owner = t.idx;
    repeat (5) begin
      cyc(all_req(), 1, 1, t);
      sbx.chk_eq(t.idx, owner, "locked owner keeps grant");
    end
    cyc(all_req(), 0, 1, t);
    sbx.chk_eq(t.idx, (owner + 1) % cfg.N, "next requester after unlock");
    idle();
  endtask
endclass
