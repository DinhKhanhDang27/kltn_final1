// File: prim_fifo_sync_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi, đọc, xóa ngẫu nhiên ở sáu mức tải, so mô hình từng chu kỳ.
class prim_fifo_sync_random_corner_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_random_corner_seq)
  function new(string name = "prim_fifo_sync_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    int unsigned p[6][2] = '{'{90, 20}, '{20, 90}, '{50, 50}, '{100, 100}, '{5, 5}, '{70, 70}};
    foreach (p[i])
      repeat (1500) cyc(rnd_pct(p[i][0]), rdat(), rnd_pct(p[i][1]), (rnd() % 500) == 0, t);
    sbx.chk(sbx.pushed > 500 && sbx.popped > 500, "enough traffic");
  endtask
endclass
