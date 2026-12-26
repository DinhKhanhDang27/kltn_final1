// File: dmi_axi_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của dmi_axi.
module dmi_axi_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import dmi_axi_dv_pkg::*;
  parameter int unsigned IdWidth = 4;

  logic clk = 0;
  always #10 clk = ~clk;
  dmi_axi_ctrl_if ctrl_intf (clk);
  axi_if axi_m (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n && ctrl_intf.rst_sys_n)
  );
  logic [IdWidth-1:0] m_awid, m_arid;
  assign axi_m.awid = 12'(m_awid);
  assign axi_m.arid = 12'(m_arid);

  dmi_axi #(
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i           (clk),
      .rst_ni          (ctrl_intf.rst_n),
      .rst_sys_ni      (ctrl_intf.rst_sys_n),
      .dmi_req_valid_i (ctrl_intf.req_valid),
      .dmi_req_ready_o (ctrl_intf.req_ready),
      .dmi_req_addr_i  (ctrl_intf.req_addr),
      .dmi_req_data_i  (ctrl_intf.req_data),
      .dmi_req_op_i    (ctrl_intf.req_op),
      .dmi_resp_valid_o(ctrl_intf.resp_valid),
      .dmi_resp_ready_i(ctrl_intf.resp_ready),
      .dmi_resp_data_o (ctrl_intf.resp_data),
      .dmi_resp_resp_o (ctrl_intf.resp_resp),
      .ndmreset_o      (ctrl_intf.ndmreset),
      .m_awvalid_o     (axi_m.awvalid),
      .m_awaddr_o      (axi_m.awaddr),
      .m_awlen_o       (axi_m.awlen),
      .m_awsize_o      (axi_m.awsize),
      .m_awburst_o     (axi_m.awburst),
      .m_awprot_o      (axi_m.awprot),
      .m_wvalid_o      (axi_m.wvalid),
      .m_wdata_o       (axi_m.wdata),
      .m_wstrb_o       (axi_m.wstrb),
      .m_wlast_o       (axi_m.wlast),
      .m_bready_o      (axi_m.bready),
      .m_arvalid_o     (axi_m.arvalid),
      .m_araddr_o      (axi_m.araddr),
      .m_arlen_o       (axi_m.arlen),
      .m_arsize_o      (axi_m.arsize),
      .m_arburst_o     (axi_m.arburst),
      .m_arprot_o      (axi_m.arprot),
      .m_rready_o      (axi_m.rready),
      .m_awready_i     (axi_m.awready),
      .m_wready_i      (axi_m.wready),
      .m_bvalid_i      (axi_m.bvalid),
      .m_bresp_i       (axi_m.bresp),
      .m_arready_i     (axi_m.arready),
      .m_rvalid_i      (axi_m.rvalid),
      .m_rdata_i       (axi_m.rdata),
      .m_rresp_i       (axi_m.rresp),
      .m_awid_o        (m_awid),
      .m_arid_o        (m_arid)
  );

  // xsim 2023.2 bỏ mất phép gán của resp_valid_d (docs/uvm_bug_report.md): cấp lại đúng phương trình RTL
  initial
    force u_dut.resp_valid_d = u_dut.req_hs ? 1'b1 : (u_dut.resp_valid_q && !u_dut.dmi_resp_ready_i);

  initial begin
    dmi_axi_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.axi_vif  = axi_m;
    cfg.IdWidth  = IdWidth;
    uvm_config_db#(dmi_axi_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
