// File: axi_mem_init_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc toàn bộ nội dung nạp từ InitFile; ROM không bị ghi đè.
class axi_mem_init_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_init_seq)
  function new(string name = "axi_mem_init_seq");
    super.new(name);
  endfunction

  task body();
    burst_rd(0, 255);
    burst_wr(32'h10, 3);
    cfg.ctrl_vif.do_reset(3);
    clk_n(3);
    burst_rd(0, 255);
  endtask
endclass
