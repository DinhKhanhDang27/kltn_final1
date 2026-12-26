// File: prim_arb_rr_no_ack_seq.sv
// Tác giả: Phạm Chí Đạt
// Không ack thì thứ tự ưu tiên không tiến.
class prim_arb_rr_no_ack_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_no_ack_seq)
  function new(string name = "prim_arb_rr_no_ack_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    repeat (5) begin
      cyc(all_req(), 0, 0, t);
      sbx.chk_eq(t.idx, 0, "grant unchanged without ack");
    end
    cyc(all_req(), 0, 1, t);
    cyc(all_req(), 0, 0, t);
    sbx.chk_eq(t.idx, 1 % cfg.N, "pointer moves only after ack");
    idle();
  endtask
endclass
