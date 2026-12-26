// File: prim_fifo_sync_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset khi FIFO đang có dữ liệu: rỗng lại, dùng được ngay.
class prim_fifo_sync_reset_corner_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_reset_corner_seq)
  function new(string name = "prim_fifo_sync_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    fill(cfg.Depth / 2 + 1);
    idle();
    cfg.ctrl_vif.do_reset(2);
    sbx.model_reset();
    @(posedge cfg.ctrl_vif.clk);
    cyc(.t(t));
    sbx.chk_eq({t.rvalid, t.depth}, 0, "empty after mid-traffic reset");
    fill(1);
    idle(2);
    drain(2);
  endtask
endclass
