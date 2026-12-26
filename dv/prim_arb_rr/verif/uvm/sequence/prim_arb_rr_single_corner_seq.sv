// File: prim_arb_rr_single_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bên vừa thắng yêu cầu lại một mình vẫn được cấp liên tục; yêu cầu rời ngay.
class prim_arb_rr_single_corner_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_single_corner_seq)
  function new(string name = "prim_arb_rr_single_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    repeat (4) cyc(64'd1 << (cfg.N - 1), 0, 1, t);
    sbx.chk(t.vld, "same requester granted back-to-back");
    repeat (3) begin
      cyc(0, 0, 1, t);
      sbx.chk_eq({t.vld, t.gnt}, 0, "ack without request grants nothing");
    end
    cyc(all_req(), 0, 1, t);
    sbx.chk_eq(t.idx, 0, "idle ack does not move the pointer");
    idle();
  endtask
endclass
