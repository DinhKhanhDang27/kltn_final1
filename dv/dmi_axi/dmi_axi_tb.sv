// Wrapper testbench của dmi_axi: cổng DMI rời, cổng AXI m_axi_* cho AxiRam (cocotbext-axi), inject_resp ép mã
// BRESP/RRESP (0 = để nguyên phản hồi của RAM) để thử đường lỗi. Chỉ dùng cho DV (extra_rtl trong tests.yml).
`timescale 1ns / 1ps
module dmi_axi_tb #(
    parameter int unsigned IdWidth = 4
) (
    input logic       clk_i,
    input logic       rst_ni,
    input logic       rst_sys_ni,
    input logic [1:0] inject_resp,

    input  logic        dmi_req_valid,
    output logic        dmi_req_ready,
    input  logic [ 6:0] dmi_req_addr,
    input  logic [31:0] dmi_req_data,
    input  logic [ 1:0] dmi_req_op,
    output logic        dmi_resp_valid,
    input  logic        dmi_resp_ready,
    output logic [31:0] dmi_resp_data,
    output logic [ 1:0] dmi_resp_resp,
    output logic        ndmreset,

    output logic               m_axi_awvalid,
    input  logic               m_axi_awready,
    output logic [IdWidth-1:0] m_axi_awid,
    output logic [       31:0] m_axi_awaddr,
    output logic [        7:0] m_axi_awlen,
    output logic [        2:0] m_axi_awsize,
    output logic [        1:0] m_axi_awburst,
    output logic               m_axi_awlock,
    output logic [        3:0] m_axi_awcache,
    output logic [        2:0] m_axi_awprot,
    output logic               m_axi_wvalid,
    input  logic               m_axi_wready,
    output logic [       31:0] m_axi_wdata,
    output logic [        3:0] m_axi_wstrb,
    output logic               m_axi_wlast,
    input  logic               m_axi_bvalid,
    output logic               m_axi_bready,
    input  logic [IdWidth-1:0] m_axi_bid,
    input  logic [        1:0] m_axi_bresp,
    output logic               m_axi_arvalid,
    input  logic               m_axi_arready,
    output logic [IdWidth-1:0] m_axi_arid,
    output logic [       31:0] m_axi_araddr,
    output logic [        7:0] m_axi_arlen,
    output logic [        2:0] m_axi_arsize,
    output logic [        1:0] m_axi_arburst,
    output logic               m_axi_arlock,
    output logic [        3:0] m_axi_arcache,
    output logic [        2:0] m_axi_arprot,
    input  logic               m_axi_rvalid,
    output logic               m_axi_rready,
    input  logic [IdWidth-1:0] m_axi_rid,
    input  logic [       31:0] m_axi_rdata,
    input  logic [        1:0] m_axi_rresp,
    input  logic               m_axi_rlast
);

  assign m_axi_awlock  = 1'b0;
  assign m_axi_awcache = 4'd0;
  assign m_axi_arlock  = 1'b0;
  assign m_axi_arcache = 4'd0;

  logic [1:0] bresp_dut, rresp_dut;
  assign bresp_dut = (inject_resp != 2'b00) ? inject_resp : m_axi_bresp;
  assign rresp_dut = (inject_resp != 2'b00) ? inject_resp : m_axi_rresp;

  dmi_axi #(
      .IdWidth   (IdWidth),
      .AbitsWidth(7)
  ) u_dut (
      .clk_i,
      .rst_ni,
      .rst_sys_ni,
      .dmi_req_valid_i (dmi_req_valid),
      .dmi_req_ready_o (dmi_req_ready),
      .dmi_req_addr_i  (dmi_req_addr),
      .dmi_req_data_i  (dmi_req_data),
      .dmi_req_op_i    (dmi_req_op),
      .dmi_resp_valid_o(dmi_resp_valid),
      .dmi_resp_ready_i(dmi_resp_ready),
      .dmi_resp_data_o (dmi_resp_data),
      .dmi_resp_resp_o (dmi_resp_resp),
      .ndmreset_o      (ndmreset),
      .m_awvalid_o     (m_axi_awvalid),
      .m_awready_i     (m_axi_awready),
      .m_awid_o        (m_axi_awid),
      .m_awaddr_o      (m_axi_awaddr),
      .m_awlen_o       (m_axi_awlen),
      .m_awsize_o      (m_axi_awsize),
      .m_awburst_o     (m_axi_awburst),
      .m_awprot_o      (m_axi_awprot),
      .m_wvalid_o      (m_axi_wvalid),
      .m_wready_i      (m_axi_wready),
      .m_wdata_o       (m_axi_wdata),
      .m_wstrb_o       (m_axi_wstrb),
      .m_wlast_o       (m_axi_wlast),
      .m_bvalid_i      (m_axi_bvalid),
      .m_bready_o      (m_axi_bready),
      .m_bresp_i       (bresp_dut),
      .m_arvalid_o     (m_axi_arvalid),
      .m_arready_i     (m_axi_arready),
      .m_arid_o        (m_axi_arid),
      .m_araddr_o      (m_axi_araddr),
      .m_arlen_o       (m_axi_arlen),
      .m_arsize_o      (m_axi_arsize),
      .m_arburst_o     (m_axi_arburst),
      .m_arprot_o      (m_axi_arprot),
      .m_rvalid_i      (m_axi_rvalid),
      .m_rready_o      (m_axi_rready),
      .m_rdata_i       (m_axi_rdata),
      .m_rresp_i       (rresp_dut)
  );

endmodule
