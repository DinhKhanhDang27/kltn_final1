// File: axi_mem_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của axi_mem.
module axi_mem_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import axi_mem_dv_pkg::*;
  parameter int unsigned DepthWords = 1024;
  parameter int unsigned IdWidth = 6;
  parameter int unsigned ReadOnly = 0;
  parameter int unsigned UseInit = 0;
  // đường dẫn tính từ thư mục chạy build/uvm/axi_mem/<cfg>/runs/<seq>
  localparam string InitPath = "../../../../../../dv/axi_mem/init.hex";

  logic clk = 0;
  always #10 clk = ~clk;
  axi_mem_ctrl_if ctrl_intf (clk);
  axi_if axi_s (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  logic [IdWidth-1:0] s_bid, s_rid;
  assign axi_s.bid = 12'(s_bid);
  assign axi_s.rid = 12'(s_rid);

  axi_mem #(
      .DepthWords(DepthWords),
      .IdWidth   (IdWidth),
      .ReadOnly  (ReadOnly != 0),
      .InitFile  (UseInit != 0 ? InitPath : "")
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
      .s_awsize_i(axi_s.awsize),
      .s_awburst_i(axi_s.awburst),
      .s_awlock_i(axi_s.awlock),
      .s_awcache_i(axi_s.awcache),
      .s_arsize_i(axi_s.arsize),
      .s_arburst_i(axi_s.arburst),
      .s_arlock_i(axi_s.arlock),
      .s_arcache_i(axi_s.arcache),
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
      .s_rid_o(s_rid)
  );

  initial begin
    axi_mem_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.axi_vif    = axi_s;
    cfg.DepthWords = DepthWords;
    cfg.IdWidth    = IdWidth;
    cfg.ReadOnly   = ReadOnly != 0;
    cfg.HasInit    = UseInit != 0;
    uvm_config_db#(axi_mem_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
