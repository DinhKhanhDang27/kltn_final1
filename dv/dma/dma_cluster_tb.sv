// Wrapper tích hợp DMA → sha256_cluster (sinh từ dma_tb.sv, dùng cho test tích hợp):  cổng thanh ghi s_axi_* (AxiMaster), cổng đọc m_axi_* (AxiRamRead) với các trường AXI cố định,
// cổng AXIS msg_*. inject_rerr ép RRESP = SLVERR để thử đường lỗi. Chỉ dùng cho DV (extra_rtl trong tests.yml).
`timescale 1ns / 1ps
module dma_cluster_tb #(
    parameter int unsigned DmaMaxBurst = 16,
    parameter int unsigned IdWidth = 4,
    parameter int unsigned NumCores = 2
) (
    input logic clk_i,
    input logic rst_ni,
    input logic inject_rerr,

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
    input  logic               m_axi_rlast,

    input logic [73:0] apb_req_i,
    output logic [33:0] apb_rsp_o,
    output logic cluster_irq,
    output logic irq
);

  logic msg_tvalid, msg_tready, msg_tlast;
  logic [31:0] msg_tdata;
  logic [ 3:0] msg_tkeep;
  logic [52:0] msg_tuser;

  sha256_cluster #(
      .NumCores(NumCores)
  ) u_cluster (
      .clk_i,
      .rst_ni,
      .msg_tvalid_i(msg_tvalid),
      .msg_tready_o(msg_tready),
      .msg_tdata_i (msg_tdata),
      .msg_tkeep_i (msg_tkeep),
      .msg_tlast_i (msg_tlast),
      .msg_tuser_i (sha256_cluster_pkg::msg_user_t'(msg_tuser)),
      .apb_req_i   (apb_pkg::apb_req_t'(apb_req_i)),
      .apb_rsp_o   (apb_rsp_o),
      .irq_o       (cluster_irq)
  );

  assign m_axi_arid    = '0;
  assign m_axi_arsize  = 3'd2;
  assign m_axi_arburst = 2'd1;
  assign m_axi_arlock  = 1'b0;
  assign m_axi_arcache = 4'd0;
  assign m_axi_arprot  = 3'd0;

  logic [1:0] rresp_dut;
  assign rresp_dut = inject_rerr ? 2'b10 : m_axi_rresp;

  dma #(
      .DmaMaxBurst(DmaMaxBurst),
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i,
      .rst_ni,
      .s_awvalid_i (s_axi_awvalid),
      .s_awready_o (s_axi_awready),
      .s_awid_i    (s_axi_awid),
      .s_awaddr_i  (s_axi_awaddr),
      .s_awlen_i   (s_axi_awlen),
      .s_awprot_i  (s_axi_awprot),
      .s_wvalid_i  (s_axi_wvalid),
      .s_wready_o  (s_axi_wready),
      .s_wdata_i   (s_axi_wdata),
      .s_wstrb_i   (s_axi_wstrb),
      .s_wlast_i   (s_axi_wlast),
      .s_bvalid_o  (s_axi_bvalid),
      .s_bready_i  (s_axi_bready),
      .s_bid_o     (s_axi_bid),
      .s_bresp_o   (s_axi_bresp),
      .s_arvalid_i (s_axi_arvalid),
      .s_arready_o (s_axi_arready),
      .s_arid_i    (s_axi_arid),
      .s_araddr_i  (s_axi_araddr),
      .s_arlen_i   (s_axi_arlen),
      .s_arprot_i  (s_axi_arprot),
      .s_rvalid_o  (s_axi_rvalid),
      .s_rready_i  (s_axi_rready),
      .s_rid_o     (s_axi_rid),
      .s_rdata_o   (s_axi_rdata),
      .s_rresp_o   (s_axi_rresp),
      .s_rlast_o   (s_axi_rlast),
      .m_arvalid_o (m_axi_arvalid),
      .m_arready_i (m_axi_arready),
      .m_araddr_o  (m_axi_araddr),
      .m_arlen_o   (m_axi_arlen),
      .m_rvalid_i  (m_axi_rvalid),
      .m_rready_o  (m_axi_rready),
      .m_rdata_i   (m_axi_rdata),
      .m_rresp_i   (rresp_dut),
      .m_rlast_i   (m_axi_rlast),
      .msg_tvalid_o(msg_tvalid),
      .msg_tready_i(msg_tready),
      .msg_tdata_o (msg_tdata),
      .msg_tkeep_o (msg_tkeep),
      .msg_tlast_o (msg_tlast),
      .msg_tuser_o (msg_tuser),
      .irq_o       (irq)
  );

  logic unused;
  assign unused = ^{s_axi_awsize, s_axi_awburst, s_axi_awlock, s_axi_awcache, s_axi_arsize, s_axi_arburst,
                    s_axi_arlock, s_axi_arcache, m_axi_rid};

endmodule
