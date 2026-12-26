// File: intmap_map_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mặt nạ từng bit, đổi mặt nạ khi nguồn đang bật, mức không bị chốt.
class intmap_map_corner_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_map_corner_seq)
  function new(string name = "intmap_map_corner_seq");
    super.new(name);
  endfunction

  task body();
    set_irq('1);
    for (int i = 0; i < 15; i++) begin
      wr(ENABLE, 32'd1 << i);
      clk_n(1);
      sb.chk_eq(cfg.ctrl_vif.irq_fast, 15'd1 << i, "only enabled source passes");
    end
    wr(ENABLE, 0);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq_fast, 0, "all masked");
    rd_chk(RAW, 32'h7FFF, "RAW not masked");
    set_irq(0);
    wr(ENABLE, 32'h7FFF);
    rd_chk(STATUS, 0, "level is not latched");
  endtask
endclass
