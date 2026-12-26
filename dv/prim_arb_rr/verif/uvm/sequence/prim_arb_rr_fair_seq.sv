// File: prim_arb_rr_fair_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi bên yêu cầu liên tục: thứ tự 0..N-1 lặp lại, số lần cấp bằng nhau.
class prim_arb_rr_fair_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_fair_seq)
  function new(string name = "prim_arb_rr_fair_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    for (int unsigned k = 0; k < 6 * cfg.N; k++) begin
      cyc(all_req(), 0, 1, t);
      sbx.chk_eq(t.idx, k % cfg.N, "round-robin order");
    end
    idle();
    clk_n(1);
    for (int unsigned k = 0; k < cfg.N; k++) sbx.chk_eq(sbx.grants[k], 6, "equal grant count");
  endtask
endclass
