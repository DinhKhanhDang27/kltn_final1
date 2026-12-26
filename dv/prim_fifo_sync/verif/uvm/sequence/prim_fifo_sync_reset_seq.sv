// File: prim_fifo_sync_reset_seq.sv
// Tác giả: Phạm Chí Đạt
// Sau reset FIFO rỗng, sẵn sàng nhận, không có rvalid.
class prim_fifo_sync_reset_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_reset_seq)
  function new(string name = "prim_fifo_sync_reset_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    cyc(.t(t));
    sbx.chk_eq({t.rvalid, t.wready, t.depth}, {1'b0, 1'b1, 16'd0}, "state after reset");
    fill(2);
    idle(3);
    drain(4);
    sbx.chk_eq(sbx.popped, 2, "two items through");
  endtask
endclass
