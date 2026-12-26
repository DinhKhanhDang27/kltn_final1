// File: axi_mem_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset không đổi nội dung bộ nhớ; reset giữa burst rồi chạy tiếp bình thường.
class axi_mem_reset_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_reset_corner_seq)
  function new(string name = "axi_mem_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t = mk(0, 0, 63);
    burst_wr(0, 63);
    cfg.ctrl_vif.do_reset(3);
    clk_n(3);
    burst_rd(0, 63);
    axi_vif.chk_en = 0;
    send(t);
    clk_n(20);
    cfg.ctrl_vif.do_reset(3);
    clk_n(3);
    axi_vif.chk_en = 1;
    burst_rd(0, 63);
    burst_wr(32'h20, 3);
    burst_rd(32'h20, 3);
  endtask
endclass
