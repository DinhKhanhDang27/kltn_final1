// File: prim_fifo_sync_clear_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// clr_i cùng chu kỳ với ghi và đọc: xóa thắng.
class prim_fifo_sync_clear_corner_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_clear_corner_seq)
  function new(string name = "prim_fifo_sync_clear_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    fill(cfg.Depth / 2);
    idle(2);
    cyc(1, rdat(), 1, 1, t);
    repeat (3) begin
      cyc(.t(t));
      sbx.chk_eq({t.rvalid, t.depth}, 0, "clear wins over write and read");
    end
    repeat (3) cyc(1, rdat(), 0, 1, t);
    idle(3);
  endtask
endclass
