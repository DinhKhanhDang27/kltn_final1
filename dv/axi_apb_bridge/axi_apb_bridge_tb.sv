// Wrapper testbench của axi_apb_bridge: cổng AXI đặt tên theo tiền tố s_axi_* cho cocotbext-axi và tách struct APB
// thành tín hiệu rời. Chỉ dùng cho DV (khai báo extra_rtl trong tests.yml), không thuộc RTL của IP.
`timescale 1ns / 1ps
module axi_apb_bridge_tb #(
    parameter int unsigned IdWidth = 4
) (
    input logic clk_i,
    input logic rst_ni,

    input  logic               s_axi_awvalid,
    output logic               s_axi_awready,
    input  logic [IdWidth-1:0] s_axi_awid,
    input  logic [       31:0] s_axi_awaddr,
    input  logic [        7:0] s_axi_awlen,
    input  logic [        2:0] s_axi_awsize,
    input  logic [        1:0] s_axi_awburst,
    input  logic               s_axi_awlock,
    input  logic [        3:0] s_axi_awcache,
    input  logic [        2:0] s_axi_awprot,
    input  logic               s_axi_wvalid,
    output logic               s_axi_wready,
    input  logic [       31:0] s_axi_wdata,
    input  logic [        3:0] s_axi_wstrb,
    input  logic               s_axi_wlast,
    output logic               s_axi_bvalid,
    input  logic               s_axi_bready,
    output logic [IdWidth-1:0] s_axi_bid,
    output logic [        1:0] s_axi_bresp,
    input  logic               s_axi_arvalid,
    output logic               s_axi_arready,
    input  logic [IdWidth-1:0] s_axi_arid,
    input  logic [       31:0] s_axi_araddr,
    input  logic [        7:0] s_axi_arlen,
    input  logic [        2:0] s_axi_arsize,
    input  logic [        1:0] s_axi_arburst,
    input  logic               s_axi_arlock,
    input  logic [        3:0] s_axi_arcache,
    input  logic [        2:0] s_axi_arprot,
    output logic               s_axi_rvalid,
    input  logic               s_axi_rready,
    output logic [IdWidth-1:0] s_axi_rid,
    output logic [       31:0] s_axi_rdata,
    output logic [        1:0] s_axi_rresp,
    output logic               s_axi_rlast,

    output logic        apb_psel,
    output logic        apb_penable,
    output logic        apb_pwrite,
    output logic [31:0] apb_paddr,
    output logic [31:0] apb_pwdata,
    output logic [ 3:0] apb_pstrb,
    output logic [ 2:0] apb_pprot,
    input  logic        apb_pready,
    input  logic [31:0] apb_prdata,
    input  logic        apb_pslverr
);

  apb_pkg::apb_req_t req;
  apb_pkg::apb_rsp_t rsp;

  assign {apb_psel, apb_penable, apb_pwrite, apb_paddr, apb_pwdata, apb_pstrb, apb_pprot} = req;
  assign rsp = {apb_pready, apb_prdata, apb_pslverr};

  axi_apb_bridge #(
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i,
      .rst_ni,
      .s_awvalid_i(s_axi_awvalid),
      .s_awready_o(s_axi_awready),
      .s_awid_i   (s_axi_awid),
      .s_awaddr_i (s_axi_awaddr),
      .s_awlen_i  (s_axi_awlen),
      .s_awprot_i (s_axi_awprot),
      .s_wvalid_i (s_axi_wvalid),
      .s_wready_o (s_axi_wready),
      .s_wdata_i  (s_axi_wdata),
      .s_wstrb_i  (s_axi_wstrb),
      .s_wlast_i  (s_axi_wlast),
      .s_bvalid_o (s_axi_bvalid),
      .s_bready_i (s_axi_bready),
      .s_bid_o    (s_axi_bid),
      .s_bresp_o  (s_axi_bresp),
      .s_arvalid_i(s_axi_arvalid),
      .s_arready_o(s_axi_arready),
      .s_arid_i   (s_axi_arid),
      .s_araddr_i (s_axi_araddr),
      .s_arlen_i  (s_axi_arlen),
      .s_arprot_i (s_axi_arprot),
      .s_rvalid_o (s_axi_rvalid),
      .s_rready_i (s_axi_rready),
      .s_rid_o    (s_axi_rid),
      .s_rdata_o  (s_axi_rdata),
      .s_rresp_o  (s_axi_rresp),
      .s_rlast_o  (s_axi_rlast),
      .apb_req_o  (req),
      .apb_rsp_i  (rsp)
  );

  // Các trường AXI không dùng (size/burst/lock/cache): chỉ để cocotbext-axi nối bus
  logic unused;
  assign unused = ^{s_axi_awsize, s_axi_awburst, s_axi_awlock, s_axi_awcache,
                    s_axi_arsize, s_axi_arburst, s_axi_arlock, s_axi_arcache};

endmodule
