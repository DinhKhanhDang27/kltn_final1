// File: prim_fifo_sync_fill_drain_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi đầy rồi đọc hết, đúng thứ tự.
class prim_fifo_sync_fill_drain_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_fill_drain_seq)
  function new(string name = "prim_fifo_sync_fill_drain_seq");
    super.new(name);
  endfunction

  task body();
    fill(cfg.Depth);
    idle(3);
    drain(cfg.Depth + 4);
    sbx.chk_eq(sbx.popped, cfg.Depth, "all items read");
  endtask
endclass
