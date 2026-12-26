// File: sysctrl_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: chờ hết reset, đo độ dài đoạn rst_sys_n thấp, tạo xung nguồn reset.
class sysctrl_base_seq extends apb_base_seq;
  `uvm_object_utils(sysctrl_base_seq)
  sysctrl_env        env_h;
  sysctrl_config     cfg;
  sysctrl_scoreboard sbx;

  function new(string name = "sysctrl_base_seq");
    super.new(name);
  endfunction

  function void bind_env(sysctrl_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  task wait_up();
    do clk_n(1); while (!cfg.ctrl_vif.rst_sys_n);
  endtask

  // Chờ rst_sys_n xuống rồi đếm số cạnh thấy nó thấp
  task measure_low(output int unsigned n);
    int unsigned guard = 0;
    n = 0;
    while (cfg.ctrl_vif.rst_sys_n && guard < 50) begin
      clk_n(1);
      guard++;
    end
    while (!cfg.ctrl_vif.rst_sys_n && n < 5000) begin
      clk_n(1);
      n++;
    end
  endtask

  task src_pulse(bit is_ndm, int unsigned width = 1);
    if (is_ndm) cfg.ctrl_vif.ndm <= 1;
    else cfg.ctrl_vif.wdt <= 1;
    clk_n(width);
    cfg.ctrl_vif.ndm <= 0;
    cfg.ctrl_vif.wdt <= 0;
  endtask
endclass
