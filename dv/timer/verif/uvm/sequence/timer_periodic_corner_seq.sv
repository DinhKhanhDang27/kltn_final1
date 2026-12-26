// File: timer_periodic_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// CMP = 0 đặt cờ mỗi clock và thắng lệnh xóa; hai kênh chu kỳ khác nhau độc lập.
class timer_periodic_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_periodic_corner_seq)
  function new(string name = "timer_periodic_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned hits[2];
    bit [31:0] d;
    wr(INTR_ENABLE, 3);
    wr(TIMER0_CMP, 0);
    wr(TIMER0_CTRL, 3);
    repeat (5) wr(INTR_STATE, 1);
    rd_chk(INTR_STATE, 1, "set wins every cycle");
    wr(TIMER0_CTRL, 0);
    wr(INTR_STATE, 1);
    rd_chk(INTR_STATE, 0, "stops after disable");
    wr(TIMER0_CMP, 50);
    wr(TIMER1_CMP, 70);
    wr(TIMER0_CTRL, 3);
    wr(TIMER1_CTRL, 3);
    repeat (3500) begin
      clk_n(1);
      if (cfg.ctrl_vif.irq) begin
        rd(INTR_STATE, d);
        hits[0] += d[0];
        hits[1] += d[1];
        wr(INTR_STATE, d);
      end
      if (hits[0] >= 14 && hits[1] >= 10) break;
    end
    sb.chk(hits[0] inside {[13 : 15]} && hits[1] == 10, $sformatf("hits %0d %0d", hits[0], hits[1]
           ));
  endtask
endclass
