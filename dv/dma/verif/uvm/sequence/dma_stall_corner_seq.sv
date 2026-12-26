// File: dma_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bộ nhớ chậm và tready thấp ngẫu nhiên: không mất, không lặp beat.
class dma_stall_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_stall_corner_seq)
  function new(string name = "dma_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned p[4] = '{20, 50, 80, 100};
    foreach (p[i]) begin
      sink.ready_pct = p[i];
      mem.valid_pct  = p[3-i];
      mem.ready_pct  = p[3-i];
      xfer(32'h1F00 + 4 * i, rnd_range(300, 700));
    end
  endtask
endclass
