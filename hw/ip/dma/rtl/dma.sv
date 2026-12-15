// =============================================================================
// dma.sv — DMA một kênh MEM2STREAM: cổng thanh ghi AXI → cầu APB → thanh ghi → lõi (D94, D95)
//
// Tham chiếu: doc/SPEC.md (BLK-DMA-001). Ngắt mức irq_o = |(INTR_STATE & INTR_ENABLE) (D55).
// =============================================================================
module dma
  import dma_reg_pkg::*;
#(
    parameter int unsigned DmaMaxBurst = 16,
    parameter int unsigned IdWidth = 4
) (
    input logic clk_i,
    input logic rst_ni,

    // Cổng thanh ghi: AXI4 slave, giao dịch đơn
    input  logic               s_awvalid_i,
    output logic               s_awready_o,
    input  logic [IdWidth-1:0] s_awid_i,
    input  logic [       31:0] s_awaddr_i,
    input  logic [        7:0] s_awlen_i,
    input  logic [        2:0] s_awprot_i,
    input  logic               s_wvalid_i,
    output logic               s_wready_o,
    input  logic [       31:0] s_wdata_i,
    input  logic [        3:0] s_wstrb_i,
    input  logic               s_wlast_i,
    output logic               s_bvalid_o,
    input  logic               s_bready_i,
    output logic [IdWidth-1:0] s_bid_o,
    output logic [        1:0] s_bresp_o,
    input  logic               s_arvalid_i,
    output logic               s_arready_o,
    input  logic [IdWidth-1:0] s_arid_i,
    input  logic [       31:0] s_araddr_i,
    input  logic [        7:0] s_arlen_i,
    input  logic [        2:0] s_arprot_i,
    output logic               s_rvalid_o,
    input  logic               s_rready_i,
    output logic [IdWidth-1:0] s_rid_o,
    output logic [       31:0] s_rdata_o,
    output logic [        1:0] s_rresp_o,
    output logic               s_rlast_o,

    // AXI4 master M2: chỉ kênh đọc
    output logic        m_arvalid_o,
    input  logic        m_arready_i,
    output logic [31:0] m_araddr_o,
    output logic [ 7:0] m_arlen_o,
    input  logic        m_rvalid_i,
    output logic        m_rready_o,
    input  logic [31:0] m_rdata_i,
    input  logic [ 1:0] m_rresp_i,
    input  logic        m_rlast_i,

    // AXI4-Stream tới cụm SHA-256
    output logic        msg_tvalid_o,
    input  logic        msg_tready_i,
    output logic [31:0] msg_tdata_o,
    output logic [ 3:0] msg_tkeep_o,
    output logic        msg_tlast_o,
    output logic [52:0] msg_tuser_o,

    output logic irq_o
);

  apb_pkg::apb_req_t apb_req;
  apb_pkg::apb_rsp_t apb_rsp;
  dma_reg2hw_t reg2hw;
  dma_hw2reg_t hw2reg;
  logic done_pulse;

  /* axi_apb_bridge AUTO_TEMPLATE (
       .apb_req_o (apb_req[]),
       .apb_rsp_i (apb_rsp[]),
     ); */
  axi_apb_bridge #(
      .IdWidth(IdWidth)
  ) u_bridge (
      /*AUTOINST*/
      // Outputs
      .s_awready_o  (s_awready_o),
      .s_wready_o  (s_wready_o),
      .s_bvalid_o  (s_bvalid_o),
      .s_bid_o   (s_bid_o[IdWidth-1:0]),
      .s_bresp_o  (s_bresp_o[1:0]),
      .s_arready_o  (s_arready_o),
      .s_rvalid_o  (s_rvalid_o),
      .s_rid_o   (s_rid_o[IdWidth-1:0]),
      .s_rdata_o  (s_rdata_o[31:0]),
      .s_rresp_o  (s_rresp_o[1:0]),
      .s_rlast_o  (s_rlast_o),
      .apb_req_o  (apb_req),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_ni),
      .s_awvalid_i  (s_awvalid_i),
      .s_awid_i   (s_awid_i[IdWidth-1:0]),
      .s_awaddr_i  (s_awaddr_i[31:0]),
      .s_awlen_i  (s_awlen_i[7:0]),
      .s_awprot_i  (s_awprot_i[2:0]),
      .s_wvalid_i  (s_wvalid_i),
      .s_wdata_i  (s_wdata_i[31:0]),
      .s_wstrb_i  (s_wstrb_i[3:0]),
      .s_wlast_i  (s_wlast_i),
      .s_bready_i  (s_bready_i),
      .s_arvalid_i  (s_arvalid_i),
      .s_arid_i   (s_arid_i[IdWidth-1:0]),
      .s_araddr_i  (s_araddr_i[31:0]),
      .s_arlen_i  (s_arlen_i[7:0]),
      .s_arprot_i  (s_arprot_i[2:0]),
      .s_rready_i  (s_rready_i),
      .apb_rsp_i  (apb_rsp)
  );  // Templated

  /* dma_reg_top AUTO_TEMPLATE (
       .apb_req_i (apb_req[]),
       .apb_rsp_o (apb_rsp[]),
       .reg2hw_o (reg2hw[]),
       .hw2reg_i (hw2reg[]),
     ); */
  dma_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o  (apb_rsp),  // Templated
      .reg2hw_o  (reg2hw),  // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .apb_req_i  (apb_req),  // Templated
      .hw2reg_i  (hw2reg)
  );  // Templated

  dma_engine #(
      .DmaMaxBurst(DmaMaxBurst)
  ) u_engine (
      .clk_i,
      .rst_ni,
      .start_i     (reg2hw.ctrl_start),
      .src_addr_i  (reg2hw.src_addr_addr),
      .len_i       (reg2hw.len_len),
      .tuser_i     ({reg2hw.tuser_hi_hi, reg2hw.tuser_lo_lo}),
      .busy_o      (hw2reg.status_busy),
      .done_o      (hw2reg.status_done),
      .err_o       (hw2reg.status_err),
      .bytes_done_o(hw2reg.bytes_done_count),
      .done_pulse_o(done_pulse),
      .m_arvalid_o,
      .m_arready_i,
      .m_araddr_o,
      .m_arlen_o,
      .m_rvalid_i,
      .m_rready_o,
      .m_rdata_i,
      .m_rresp_i,
      .m_rlast_i,
      .msg_tvalid_o,
      .msg_tready_i,
      .msg_tdata_o,
      .msg_tkeep_o,
      .msg_tlast_o,
      .msg_tuser_o
  );

  assign hw2reg.intr_state_done_set = done_pulse;
  assign irq_o = reg2hw.intr_state_done & reg2hw.intr_enable_done;

endmodule
