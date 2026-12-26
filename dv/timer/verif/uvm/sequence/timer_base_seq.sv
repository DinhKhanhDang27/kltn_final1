// File: timer_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: đo số clock tới khi ngắt lên. wr() trả về một clock sau cạnh ACCESS.
class timer_base_seq extends apb_base_seq;
  `uvm_object_utils(timer_base_seq)
  timer_env        env_h;
  timer_config     cfg;
  timer_scoreboard sbx;

  function new(string name = "timer_base_seq");
    super.new(name);
  endfunction

  function void bind_env(timer_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  localparam bit [31:0] Magic = 32'h5045_5421;

  // n = số clock kể từ cạnh ACCESS của lệnh ghi vừa xong tới cạnh đặt cờ
  task irq_after(output int unsigned n, input int unsigned max = 200000);
    n = 0;
    do begin
      clk_n(1);
      n++;
    end while (!cfg.ctrl_vif.irq && n < max);
  endtask

  task rst_after(output int unsigned n, input int unsigned max = 200000);
    n = 0;
    do begin
      clk_n(1);
      n++;
    end while (!cfg.ctrl_vif.wdt_rst && n < max);
  endtask

  task wdt_start(bit [31:0] bark, bit [31:0] bite);
    wr(WDT_BARK, bark);
    wr(WDT_BITE, bite);
    wr(INTR_ENABLE, 4'hF);
    wr(WDT_CTRL, 1);
  endtask
endclass
