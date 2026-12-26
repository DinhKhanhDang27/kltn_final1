// File: sysctrl_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của sysctrl.
module sysctrl_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import sysctrl_dv_pkg::*;
  parameter int unsigned ResetCycles = 16;
  parameter int unsigned SocTarget   = 0;

  logic clk = 0;
  always #10 clk = ~clk;
  sysctrl_ctrl_if ctrl_intf (clk);
  apb_if apb_intf (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  apb_pkg::apb_req_t apb_req;
  apb_pkg::apb_rsp_t apb_rsp;
  always_comb begin
    apb_req         = '0;
    apb_req.psel    = apb_intf.psel;
    apb_req.penable = apb_intf.penable;
    apb_req.pwrite  = apb_intf.pwrite;
    apb_req.paddr   = apb_intf.paddr;
    apb_req.pwdata  = apb_intf.pwdata;
    apb_req.pstrb   = apb_intf.pstrb;
    apb_req.pprot   = apb_intf.pprot;
  end
  assign apb_intf.pready  = apb_rsp.pready;
  assign apb_intf.prdata  = apb_rsp.prdata;
  assign apb_intf.pslverr = apb_rsp.pslverr;


  sysctrl #(
      .SocTarget  (SocTarget),
      .ResetCycles(ResetCycles)
  ) u_dut (
      .clk_i       (clk),
      .rst_por_ni  (ctrl_intf.rst_n),
      .apb_req_i   (apb_req),
      .apb_rsp_o   (apb_rsp),
      .wdt_rst_i   (ctrl_intf.wdt),
      .ndmreset_i  (ctrl_intf.ndm),
      .pll_locked_i(ctrl_intf.pll),
      .boot_sel_i  (ctrl_intf.boot),
      .rst_sys_no  (ctrl_intf.rst_sys_n),
      .rst_cpu_no  (ctrl_intf.rst_cpu_n)
  );


  initial begin
    sysctrl_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.apb_vif = apb_intf;
    cfg.ResetCycles = ResetCycles;
    cfg.SocTarget = SocTarget;
    uvm_config_db#(sysctrl_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
