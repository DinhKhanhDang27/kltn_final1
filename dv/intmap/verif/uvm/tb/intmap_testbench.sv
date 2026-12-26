// File: intmap_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của intmap.
module intmap_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import intmap_dv_pkg::*;


  logic clk = 0;
  always #10 clk = ~clk;
  intmap_ctrl_if ctrl_intf (clk);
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


  intmap u_dut (
      .clk_i         (clk),
      .rst_ni        (ctrl_intf.rst_n),
      .apb_req_i     (apb_req),
      .apb_rsp_o     (apb_rsp),
      .irq_i         (ctrl_intf.irq),
      .irq_fast_o    (ctrl_intf.irq_fast),
      .irq_software_o(ctrl_intf.irq_software)
  );


  initial begin
    intmap_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.apb_vif  = apb_intf;

    uvm_config_db#(intmap_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
