// File: intmap_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nguồn, mặt nạ và ngắt phần mềm ngẫu nhiên, so mô hình mỗi chu kỳ.
class intmap_random_corner_seq extends intmap_base_seq;
  `uvm_object_utils(intmap_random_corner_seq)
  function new(string name = "intmap_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    repeat (300) begin
      set_irq(rnd());
      case (rnd_range(
          0, 3
      ))
        0: wr(ENABLE, rnd() & 32'h7FFF);
        1: wr(SW_IRQ, rnd() & 1);
        2: rd_chk(RAW, cfg.ctrl_vif.irq, "RAW random");
        default: rd_chk(STATUS, cfg.ctrl_vif.irq & sbx.enable, "STATUS random");
      endcase
    end
  endtask
endclass
