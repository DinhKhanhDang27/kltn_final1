// File: timer_wdt_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Sau bite thì mức reset giữ; cấu hình sai không chạy; cấu hình nhỏ nhất 1/2.
class timer_wdt_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_wdt_corner_seq)
  function new(string name = "timer_wdt_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    bit [31:0] bad[3][2] = '{'{0, 10}, '{10, 10}, '{11, 10}};
    foreach (bad[i]) begin
      wdt_start(bad[i][0], bad[i][1]);
      clk_n(40);
      rd_chk(WDT_CTRL, 32'h501, "cfg_err, active");
      rd_chk(WDT_COUNT, 0, "counter stopped on bad config");
      wr(WDT_CTRL, 0);
    end
    wdt_start(1, 2);
    rst_after(n);
    sb.chk_eq(n, 2, "smallest config");
    rd_chk(INTR_STATE, 4, "bark before bite");
    wr(WDT_PET, Magic);
    wr(INTR_STATE, 15);
    wr(WDT_CTRL, 0);
    clk_n(20);
    sb.chk_eq(cfg.ctrl_vif.wdt_rst, 1, "wdt_rst_o held until reset");
    cfg.ctrl_vif.do_reset(2);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.wdt_rst, 0, "cleared by reset");
  endtask
endclass
