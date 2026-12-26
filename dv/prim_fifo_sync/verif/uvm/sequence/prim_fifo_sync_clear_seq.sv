// File: prim_fifo_sync_clear_seq.sv
// Tác giả: Phạm Chí Đạt
// clr_i xóa FIFO đang đầy, dùng lại được ngay.
class prim_fifo_sync_clear_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_clear_seq)
  function new(string name = "prim_fifo_sync_clear_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    fill(cfg.Depth);
    cyc(0, 0, 0, 1, t);
    cyc(.t(t));
    sbx.chk_eq({t.rvalid, t.depth}, 0, "empty after clear");
    fill(1);
    idle(2);
    drain(2);
    sbx.chk_eq(sbx.popped, 1, "only the new item is read");
  endtask
endclass
