// File: timer_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của timer.
module timer_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import timer_dv_pkg::*;


  logic clk = 0;
  always #10 clk = ~clk;
  timer_ctrl_if ctrl_intf (clk);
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


  timer u_dut (
      .clk_i      (clk),
      .rst_ni     (ctrl_intf.rst_n),
      .apb_req_i  (apb_req),
      .apb_rsp_o  (apb_rsp),
      .wdt_pause_i(ctrl_intf.pause),
      .wdt_rst_o  (ctrl_intf.wdt_rst),
      .irq_o      (ctrl_intf.irq),
      .irq_timer_o(ctrl_intf.irq_timer)
  );
  always @(ctrl_intf.dep) begin
    force u_dut.u_count64.count_q = ctrl_intf.dep_val;
    #1 release u_dut.u_count64.count_q;
  end

  initial begin
    timer_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.apb_vif  = apb_intf;

    uvm_config_db#(timer_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
