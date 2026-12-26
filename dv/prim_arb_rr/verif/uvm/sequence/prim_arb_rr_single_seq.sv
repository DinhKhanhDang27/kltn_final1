// File: prim_arb_rr_single_seq.sv
// Tác giả: Phạm Chí Đạt
// Mỗi bên yêu cầu một mình đều được cấp ngay trong chu kỳ đó.
class prim_arb_rr_single_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_single_seq)
  function new(string name = "prim_arb_rr_single_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    for (int unsigned k = 0; k < cfg.N; k++) begin
      cyc(64'd1 << k, 0, 1, t);
      sbx.chk_eq(t.gnt, 64'd1 << k, "single requester granted");
    end
    idle();
  endtask
endclass
