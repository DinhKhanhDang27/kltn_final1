// Wrapper testbench của obi_axi_bridge: cổng OBI rời, cổng AXI m_axi_* cho AxiRam (cocotbext-axi), inject_err ép
// resp = SLVERR để thử đường lỗi. Chỉ dùng cho DV (extra_rtl trong tests.yml).
`timescale 1ns / 1ps
module obi_axi_bridge_tb #(
    parameter int unsigned IdWidth = 4,
    parameter logic [3:0] AxiIdTb = 4'h5,
    parameter logic [2:0] AxProtTb = 3'b100
) (
    input logic clk_i,
    input logic rst_ni,
    input logic inject_err,

    input  logic        req,
    output logic        gnt,
    input  logic [31:0] addr,
    input  logic        we,
    input  logic [ 3:0] be,
    input  logic [31:0] wdata,
    output logic        rvalid,
    output logic [31:0] rdata,
    output logic        err,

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
  assign bresp_dut = inject_err ? 2'b10 : m_axi_bresp;
  assign rresp_dut = inject_err ? 2'b10 : m_axi_rresp;

  obi_axi_bridge #(
      .IdWidth(IdWidth),
      .AxiId  (IdWidth'(AxiIdTb)),
      .AxProt (AxProtTb)
  ) u_dut (
      .clk_i,
      .rst_ni,
      .req_i      (req),
      .gnt_o      (gnt),
      .addr_i     (addr),
      .we_i       (we),
      .be_i       (be),
      .wdata_i    (wdata),
      .rvalid_o   (rvalid),
      .rdata_o    (rdata),
      .err_o      (err),
      .m_awvalid_o(m_axi_awvalid),
      .m_awready_i(m_axi_awready),
      .m_awid_o   (m_axi_awid),
      .m_awaddr_o (m_axi_awaddr),
      .m_awlen_o  (m_axi_awlen),
      .m_awsize_o (m_axi_awsize),
      .m_awburst_o(m_axi_awburst),
      .m_awprot_o (m_axi_awprot),
      .m_wvalid_o (m_axi_wvalid),
      .m_wready_i (m_axi_wready),
      .m_wdata_o  (m_axi_wdata),
      .m_wstrb_o  (m_axi_wstrb),
      .m_wlast_o  (m_axi_wlast),
      .m_bvalid_i (m_axi_bvalid),
      .m_bready_o (m_axi_bready),
      .m_bresp_i  (bresp_dut),
      .m_arvalid_o(m_axi_arvalid),
      .m_arready_i(m_axi_arready),
      .m_arid_o   (m_axi_arid),
      .m_araddr_o (m_axi_araddr),
      .m_arlen_o  (m_axi_arlen),
      .m_arsize_o (m_axi_arsize),
      .m_arburst_o(m_axi_arburst),
      .m_arprot_o (m_axi_arprot),
      .m_rvalid_i (m_axi_rvalid),
      .m_rready_o (m_axi_rready),
      .m_rdata_i  (m_axi_rdata),
      .m_rresp_i  (rresp_dut)
  );

  logic unused;
  assign unused = ^{m_axi_bid, m_axi_rid, m_axi_rlast};

endmodule
