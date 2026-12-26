// File: timer_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mặt nạ ngắt, w1c từng bit, ghi 0 không xóa, sự kiện cùng cạnh thắng lệnh xóa.
class timer_irq_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_irq_corner_seq)
  function new(string name = "timer_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(TIMER0_CMP, 5);
    wr(TIMER1_CMP, 5);
    wr(TIMER0_CTRL, 1);
    wr(TIMER1_CTRL, 1);
    clk_n(20);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "masked");
    wr(INTR_ENABLE, 2);
    wr(INTR_STATE, 0);
    rd_chk(INTR_STATE, 3, "write 0 keeps flags");
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "enable raises irq");
    wr(INTR_STATE, 2);
    rd_chk(INTR_STATE, 1, "clear one bit");
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "irq follows mask");
    for (int unsigned c = 1; c < 10; c++) begin
      wr(TIMER0_CTRL, 0);
      wr(INTR_STATE, 1);
      wr(TIMER0_CMP, c);
      wr(TIMER0_CTRL, 1);
      wr(INTR_STATE, 1);
      clk_n(12);
      // lệnh xóa ở cạnh thứ 3 sau lệnh bật: cờ tới sớm hơn thì mất, cùng cạnh hoặc muộn hơn thì còn
      rd_chk(INTR_STATE, c >= 3, $sformatf("set versus clear, CMP %0d", c));
    end
  endtask
endclass
