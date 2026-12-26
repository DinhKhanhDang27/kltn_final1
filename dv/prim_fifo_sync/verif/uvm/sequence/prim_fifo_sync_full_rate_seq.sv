// File: prim_fifo_sync_full_rate_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi và đọc cùng lúc mỗi chu kỳ: 1 phần tử/chu kỳ.
class prim_fifo_sync_full_rate_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_full_rate_seq)
  function new(string name = "prim_fifo_sync_full_rate_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    repeat (600) cyc(1, rdat(), 1, 0, t);
    idle();
    if (cfg.Depth >= 8) sbx.chk(sbx.pushed == 600 && sbx.popped >= 597, "one item per cycle");
  endtask
endclass
