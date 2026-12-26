// File: sysctrl_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình reset theo chu kỳ: nguồn reset kéo rst_sys_n thấp ResetCycles + 2 chu kỳ; RESET_CAUSE, scratch, hold.
class sysctrl_scoreboard extends dv_scoreboard;
  `uvm_component_utils(sysctrl_scoreboard)
  uvm_analysis_imp #(apb_item, sysctrl_scoreboard) apb_imp;
  sysctrl_config cfg;
  int unsigned low_left;  // số cạnh rst_sys_n còn thấp
  bit [3:0] cause;  // {dm, sw, wdt, por}
  bit [1:0] pll_s, boot_s;
  bit [31:0] scratch[2];
  bit hold, sw_req;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void write(apb_item t);
    // mô hình lấy bus trực tiếp ở run_phase để đúng từng cạnh
  endfunction

  function void model_reset();
    low_left = cfg.ResetCycles + 2;
    cause = 4'b0001;
    {pll_s, boot_s, hold, sw_req} = 0;
    scratch = '{0, 0};
  endfunction

  function void chk_read(bit [31:0] a, bit [31:0] d);
    case (a)
      ID: chk_eq(d, 32'h5359_5343, "ID");
      VERSION: chk_eq(d, 32'h0001_0000, "VERSION");
      TARGET: chk_eq(d, (cfg.ResetCycles << 16) | 32'hF00 | cfg.SocTarget, "TARGET");
      CLK_STATUS: chk_eq(d, pll_s[1], "CLK_STATUS");
      BOOT_MODE: chk_eq(d, boot_s[1], "BOOT_MODE");
      RESET_CAUSE: chk_eq(d, cause, "RESET_CAUSE");
      SCRATCH0: chk_eq(d, scratch[0], "SCRATCH0");
      SCRATCH1: chk_eq(d, scratch[1], "SCRATCH1");
      CPU_CTRL: chk_eq(d, hold, "CPU_CTRL");
      default: chk_eq(d, 0, "read as zero");
    endcase
  endfunction

  function void step(bit wr, bit [31:0] a, bit [31:0] d);
    virtual sysctrl_ctrl_if c = cfg.ctrl_vif;
    bit [3:0] src = {c.ndm, sw_req, c.wdt, 1'b0};
    if (src != 0) low_left = cfg.ResetCycles + 2;
    else if (low_left != 0) low_left--;
    cause  = (cause & ~(wr && a == RESET_CAUSE ? d[3:0] : 4'd0)) | src;
    pll_s  = {pll_s[0], c.pll};
    boot_s = {boot_s[0], c.boot};
    sw_req = wr && a == SOFT_RESET && d[7:0] == 8'hA5;
    if (wr && a == SCRATCH0) scratch[0] = d;
    if (wr && a == SCRATCH1) scratch[1] = d;
    if (wr && a == CPU_CTRL) hold = d[0];
  endfunction

  task run_phase(uvm_phase phase);
    virtual apb_if a = cfg.apb_vif;
    model_reset();
    forever begin
      @(posedge cfg.ctrl_vif.clk);
      if (cfg.ctrl_vif.rst_n !== 1) begin
        model_reset();
        chk_eq({cfg.ctrl_vif.rst_sys_n, cfg.ctrl_vif.rst_cpu_n}, 0,
               "resets low during power-on reset");
        continue;
      end
      chk_eq(cfg.ctrl_vif.rst_sys_n, low_left == 0, "rst_sys_no");
      chk_eq(cfg.ctrl_vif.rst_cpu_n, low_left == 0 && !hold, "rst_cpu_no");
      if (a.psel && a.penable && !a.pwrite && !a.pslverr) chk_read(a.paddr, a.prdata);
      step(a.psel && a.penable && a.pwrite && !a.pslverr, a.paddr, a.pwdata);
    end
  endtask
endclass
