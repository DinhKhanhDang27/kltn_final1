// File: obi_axi_bridge_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của obi_axi_bridge.
module obi_axi_bridge_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import obi_axi_bridge_dv_pkg::*;
  parameter int unsigned IdWidth = 4;
  parameter int unsigned AxiId   = 5;
  parameter int unsigned AxProt  = 4;

  logic clk = 0;
  always #10 clk = ~clk;
  obi_axi_bridge_ctrl_if ctrl_intf (clk);
  axi_if axi_m (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  logic [IdWidth-1:0] m_awid, m_arid;
  assign axi_m.awid = 12'(m_awid);
  assign axi_m.arid = 12'(m_arid);

  obi_axi_bridge #(
      .IdWidth(IdWidth),
      .AxiId  (IdWidth'(AxiId)),
      .AxProt (3'(AxProt))
  ) u_dut (
      .clk_i      (clk),
      .rst_ni     (ctrl_intf.rst_n),
      .req_i      (ctrl_intf.req),
      .gnt_o      (ctrl_intf.gnt),
      .addr_i     (ctrl_intf.addr),
      .we_i       (ctrl_intf.we),
      .be_i       (ctrl_intf.be),
      .wdata_i    (ctrl_intf.wdata),
      .rvalid_o   (ctrl_intf.rvalid),
      .rdata_o    (ctrl_intf.rdata),
      .err_o      (ctrl_intf.err),
      .m_awvalid_o(axi_m.awvalid),
      .m_awaddr_o (axi_m.awaddr),
      .m_awlen_o  (axi_m.awlen),
      .m_awsize_o (axi_m.awsize),
      .m_awburst_o(axi_m.awburst),
      .m_awprot_o (axi_m.awprot),
      .m_wvalid_o (axi_m.wvalid),
      .m_wdata_o  (axi_m.wdata),
      .m_wstrb_o  (axi_m.wstrb),
      .m_wlast_o  (axi_m.wlast),
      .m_bready_o (axi_m.bready),
      .m_arvalid_o(axi_m.arvalid),
      .m_araddr_o (axi_m.araddr),
      .m_arlen_o  (axi_m.arlen),
      .m_arsize_o (axi_m.arsize),
      .m_arburst_o(axi_m.arburst),
      .m_arprot_o (axi_m.arprot),
      .m_rready_o (axi_m.rready),
      .m_awready_i(axi_m.awready),
      .m_wready_i (axi_m.wready),
      .m_bvalid_i (axi_m.bvalid),
      .m_bresp_i  (axi_m.bresp),
      .m_arready_i(axi_m.arready),
      .m_rvalid_i (axi_m.rvalid),
      .m_rdata_i  (axi_m.rdata),
      .m_rresp_i  (axi_m.rresp),
      .m_awid_o   (m_awid),
      .m_arid_o   (m_arid)
  );

  initial begin
    obi_axi_bridge_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.axi_vif = axi_m;
    cfg.IdWidth = IdWidth;
    cfg.AxiId = 12'(AxiId);
    cfg.AxProt = 3'(AxProt);
    uvm_config_db#(obi_axi_bridge_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
