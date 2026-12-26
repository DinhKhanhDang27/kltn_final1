// File: intmap_map_seq.sv
// Tác giả: Phạm Chí Đạt
// Từng nguồn ngắt đi đúng bit irq_fast khi được cho phép.
class intmap_map_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_map_seq)
  function new(string name = "intmap_map_seq");
    super.new(name);
  endfunction

  task body();
    wr(ENABLE, 32'h7FFF);
    for (int i = 0; i < 15; i++) begin
      set_irq(15'd1 << i);
      rd_chk(RAW, 32'd1 << i, "RAW one source");
      rd_chk(STATUS, 32'd1 << i, "STATUS one source");
      sb.chk_eq(cfg.ctrl_vif.irq_fast, 15'd1 << i, "one source mapped");
    end
    set_irq(0);
  endtask
endclass
