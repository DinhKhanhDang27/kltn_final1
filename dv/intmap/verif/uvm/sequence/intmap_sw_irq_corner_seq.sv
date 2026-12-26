// File: intmap_sw_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt phần mềm độc lập với nguồn và mặt nạ; reset xóa khi đang bật.
class intmap_sw_irq_corner_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_sw_irq_corner_seq)
  function new(string name = "intmap_sw_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    set_irq('1);
    wr(ENABLE, 0);
    wr(SW_IRQ, 32'hFFFF_FFFF);
    rd_chk(SW_IRQ, 1, "only bit 0 exists");
    wr(ENABLE, 32'h7FFF);
    clk_n(2);
    cfg.ctrl_vif.do_reset(3);
    clk_n(1);
    sb.chk_eq({cfg.ctrl_vif.irq_software, cfg.ctrl_vif.irq_fast}, 0, "outputs low after reset");
    rd_chk(ENABLE, 0, "ENABLE reset");
    set_irq(0);
  endtask
endclass
