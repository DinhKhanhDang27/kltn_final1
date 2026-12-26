// File: timer_oneshot_seq.sv
// Tác giả: Phạm Chí Đạt
// Một lần: ngắt đúng CMP tick, done lên, COUNT giữ, en = 0 xóa để chạy lại.
class timer_oneshot_seq extends timer_base_seq;
  `uvm_object_utils(timer_oneshot_seq)
  function new(string name = "timer_oneshot_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n, cmp[3] = '{2, 10, 1000};
    bit [31:0] ctrl[2] = '{TIMER0_CTRL, TIMER1_CTRL};
    bit [31:0] cmpr[2] = '{TIMER0_CMP, TIMER1_CMP};
    bit [31:0] cntr[2] = '{TIMER0_COUNT, TIMER1_COUNT};
    wr(INTR_ENABLE, 3);
    foreach (cmp[i])
      for (int c = 0; c < 2; c++) begin
        wr(cmpr[c], cmp[i]);
        wr(ctrl[c], 1);
        irq_after(n);
        sb.chk_eq(n, cmp[i], "one-shot interrupt time");
        rd_chk(INTR_STATE, 1 << c, "only this channel");
        rd_chk(ctrl[c], 32'h101, "done set");
        rd_chk(cntr[c], cmp[i], "COUNT holds CMP");
        wr(INTR_STATE, 3);
        clk_n(cmp[i] + 5);
        rd_chk(INTR_STATE, 0, "fires once");
        wr(ctrl[c], 0);
        rd_chk(cntr[c], 0, "COUNT cleared by en=0");
      end
  endtask
endclass
