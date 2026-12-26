// File: prim_fifo_sync_overflow_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi khi đầy bị bỏ; đọc khi rỗng không đổi trạng thái.
class prim_fifo_sync_overflow_corner_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_overflow_corner_seq)
  function new(string name = "prim_fifo_sync_overflow_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    drain(3);
    fill(cfg.Depth);
    repeat (5) begin
      cyc(1, rdat(), 0, 0, t);
      sbx.chk_eq(t.wready, 0, "wready low when full");
    end
    cyc(1, rdat(), 1, 0,
        t);  // đọc một phần tử trong lúc đầy: lần ghi cùng chu kỳ vẫn bị bỏ
    idle(2);
    drain(cfg.Depth + 4);
    sbx.chk_eq(sbx.popped, cfg.Depth, "dropped writes never appear");
  endtask
endclass
