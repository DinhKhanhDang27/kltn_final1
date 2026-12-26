// File: prim_arb_rr_fair_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Không đói: bên 0 yêu cầu liên tục chờ tối đa N-1 lần cấp giữa tải ngẫu nhiên.
class prim_arb_rr_fair_corner_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_fair_corner_seq)
  function new(string name = "prim_arb_rr_fair_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    int unsigned waited = 0;
    repeat (2000) begin
      cyc(({rnd(), rnd()} & all_req()) | 1, 0, 1, t);
      waited = (t.idx == 0) ? 0 : waited + 1;
      sbx.chk(waited <= cfg.N - 1, $sformatf("requester 0 skipped %0d times", waited));
    end
    idle();
  endtask
endclass
