// File: intmap_sw_irq_seq.sv
// Tác giả: Phạm Chí Đạt
// Ngắt phần mềm bật và tắt bằng SW_IRQ.
class intmap_sw_irq_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_sw_irq_seq)
  function new(string name = "intmap_sw_irq_seq");
    super.new(name);
  endfunction

  task body();
    repeat (3) begin
      wr(SW_IRQ, 1);
      clk_n(1);
      sb.chk_eq(cfg.ctrl_vif.irq_software, 1, "software interrupt set");
      wr(SW_IRQ, 0);
      clk_n(1);
      sb.chk_eq(cfg.ctrl_vif.irq_software, 0, "software interrupt cleared");
    end
  endtask
endclass
