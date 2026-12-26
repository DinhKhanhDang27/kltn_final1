// File: axi_mem_init_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi từ đầu, từ cuối và ghi một phần byte vào vùng nạp sẵn; đọc ngẫu nhiên đúng mô hình.
class axi_mem_init_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_init_corner_seq)
  function new(string name = "axi_mem_init_corner_seq");
    super.new(name);
  endfunction

  task body();
    burst_wr(0, 0);
    burst_wr(4 * 255, 0);
    repeat (20) burst_wr(4 * rnd_range(0, 240), rnd_range(0, 15), 1);
    burst_rd(0, 0);
    burst_rd(4 * 255, 0);
    repeat (40) burst_rd(4 * rnd_range(0, 240), rnd_range(0, 15));
    burst_rd(0, 255);
  endtask
endclass
