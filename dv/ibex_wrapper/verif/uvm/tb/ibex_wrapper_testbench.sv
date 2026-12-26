// File: ibex_wrapper_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của ibex_wrapper: Ibex thật, hai bộ nhớ AXI giả.
module ibex_wrapper_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import ibex_wrapper_dv_pkg::*;
  parameter int unsigned IdWidth = 4;

  logic clk = 0;
  always #10 clk = ~clk;
  ibex_wrapper_ctrl_if ctrl_intf (clk);
  axi_if axi_i (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  axi_if axi_d (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  logic [IdWidth-1:0] m0_awid, m0_arid;
  assign axi_i.awid = {1'b1, 11'(m0_awid)};
  assign axi_i.arid = {1'b1, 11'(m0_arid)};
  logic [IdWidth-1:0] m1_awid, m1_arid;
  assign axi_d.awid = 12'(m1_awid);
  assign axi_d.arid = 12'(m1_arid);

  ibex_wrapper #(
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i              (clk),
      .rst_ni             (ctrl_intf.rst_n),
      .boot_addr_i        (ctrl_intf.boot_addr),
      .irq_software_i     (ctrl_intf.irq_software),
      .irq_timer_i        (ctrl_intf.irq_timer),
      .irq_fast_i         (ctrl_intf.irq_fast),
      .debug_req_i        (ctrl_intf.debug_req),
      .core_sleep_o       (ctrl_intf.core_sleep),
      .double_fault_seen_o(ctrl_intf.double_fault),
      .m0_awvalid_o       (axi_i.awvalid),
      .m0_awaddr_o        (axi_i.awaddr),
      .m0_awlen_o         (axi_i.awlen),
      .m0_awsize_o        (axi_i.awsize),
      .m0_awburst_o       (axi_i.awburst),
      .m0_awprot_o        (axi_i.awprot),
      .m0_wvalid_o        (axi_i.wvalid),
      .m0_wdata_o         (axi_i.wdata),
      .m0_wstrb_o         (axi_i.wstrb),
      .m0_wlast_o         (axi_i.wlast),
      .m0_bready_o        (axi_i.bready),
      .m0_arvalid_o       (axi_i.arvalid),
      .m0_araddr_o        (axi_i.araddr),
      .m0_arlen_o         (axi_i.arlen),
      .m0_arsize_o        (axi_i.arsize),
      .m0_arburst_o       (axi_i.arburst),
      .m0_arprot_o        (axi_i.arprot),
      .m0_rready_o        (axi_i.rready),
      .m0_awready_i       (axi_i.awready),
      .m0_wready_i        (axi_i.wready),
      .m0_bvalid_i        (axi_i.bvalid),
      .m0_bresp_i         (axi_i.bresp),
      .m0_arready_i       (axi_i.arready),
      .m0_rvalid_i        (axi_i.rvalid),
      .m0_rdata_i         (axi_i.rdata),
      .m0_rresp_i         (axi_i.rresp),
      .m0_awid_o          (m0_awid),
      .m0_arid_o          (m0_arid),
      .m1_awvalid_o       (axi_d.awvalid),
      .m1_awaddr_o        (axi_d.awaddr),
      .m1_awlen_o         (axi_d.awlen),
      .m1_awsize_o        (axi_d.awsize),
      .m1_awburst_o       (axi_d.awburst),
      .m1_awprot_o        (axi_d.awprot),
      .m1_wvalid_o        (axi_d.wvalid),
      .m1_wdata_o         (axi_d.wdata),
      .m1_wstrb_o         (axi_d.wstrb),
      .m1_wlast_o         (axi_d.wlast),
      .m1_bready_o        (axi_d.bready),
      .m1_arvalid_o       (axi_d.arvalid),
      .m1_araddr_o        (axi_d.araddr),
      .m1_arlen_o         (axi_d.arlen),
      .m1_arsize_o        (axi_d.arsize),
      .m1_arburst_o       (axi_d.arburst),
      .m1_arprot_o        (axi_d.arprot),
      .m1_rready_o        (axi_d.rready),
      .m1_awready_i       (axi_d.awready),
      .m1_wready_i        (axi_d.wready),
      .m1_bvalid_i        (axi_d.bvalid),
      .m1_bresp_i         (axi_d.bresp),
      .m1_arready_i       (axi_d.arready),
      .m1_rvalid_i        (axi_d.rvalid),
      .m1_rdata_i         (axi_d.rdata),
      .m1_rresp_i         (axi_d.rresp),
      .m1_awid_o          (m1_awid),
      .m1_arid_o          (m1_arid)
  );

  initial begin
    ibex_wrapper_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.i_vif = axi_i;
    cfg.d_vif = axi_d;
    uvm_config_db#(ibex_wrapper_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
