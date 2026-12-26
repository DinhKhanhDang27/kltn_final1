// File: axi_mem_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Valid và ready ngẫu nhiên ở mọi kênh: không mất dữ liệu, payload ổn định.
class axi_mem_stall_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_stall_corner_seq)
  function new(string name = "axi_mem_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    fill();
    repeat (6) begin
      set_pct(rnd_range(20, 90), rnd_range(20, 90));
      burst_wr(32'h300, rnd_range(0, 40), 1);
      burst_rd(32'h300, 40);
    end
  endtask
endclass
