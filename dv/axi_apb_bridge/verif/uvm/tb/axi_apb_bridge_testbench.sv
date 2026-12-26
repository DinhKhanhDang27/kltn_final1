// File: axi_apb_bridge_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của axi_apb_bridge.
module axi_apb_bridge_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import axi_apb_bridge_dv_pkg::*;
  parameter int unsigned IdWidth = 4;

  logic clk = 0;
  always #10 clk = ~clk;
  axi_apb_bridge_ctrl_if ctrl_intf (clk);
  axi_if axi_s (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  logic [IdWidth-1:0] s_bid, s_rid;
  assign axi_s.bid = 12'(s_bid);
  assign axi_s.rid = 12'(s_rid);

  axi_apb_bridge #(
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i(clk),
      .rst_ni(ctrl_intf.rst_n),
      .s_awvalid_i(axi_s.awvalid),
      .s_awaddr_i(axi_s.awaddr),
      .s_awlen_i(axi_s.awlen),
      .s_awprot_i(axi_s.awprot),
      .s_wvalid_i(axi_s.wvalid),
      .s_wdata_i(axi_s.wdata),
      .s_wstrb_i(axi_s.wstrb),
      .s_wlast_i(axi_s.wlast),
      .s_bready_i(axi_s.bready),
      .s_arvalid_i(axi_s.arvalid),
      .s_araddr_i(axi_s.araddr),
      .s_arlen_i(axi_s.arlen),
      .s_arprot_i(axi_s.arprot),
      .s_rready_i(axi_s.rready),
      .s_awid_i(axi_s.awid[IdWidth-1:0]),
      .s_arid_i(axi_s.arid[IdWidth-1:0]),
      .s_awready_o(axi_s.awready),
      .s_wready_o(axi_s.wready),
      .s_bvalid_o(axi_s.bvalid),
      .s_bresp_o(axi_s.bresp),
      .s_arready_o(axi_s.arready),
      .s_rvalid_o(axi_s.rvalid),
      .s_rdata_o(axi_s.rdata),
      .s_rresp_o(axi_s.rresp),
      .s_rlast_o(axi_s.rlast),
      .s_bid_o(s_bid),
      .s_rid_o(s_rid),
      .apb_req_o(ctrl_intf.req),
      .apb_rsp_i(ctrl_intf.rsp)
  );

  initial begin
    axi_apb_bridge_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.axi_vif  = axi_s;
    cfg.IdWidth  = IdWidth;
    uvm_config_db#(axi_apb_bridge_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
