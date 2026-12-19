// =============================================================================
// uart.sv — UART0: APB4, 8N1, baud NCO, FIFO TX/RX 16 byte, ngắt (D49)
//
// Tham chiếu: docs/ip/uart/uart_spec.md (BLK-UART-001), D49, D60, D61, D62.
//
// Luồng: APB (uart_reg_top) → FIFO TX → uart_tx → uart_tx_o;  uart_rx_i → uart_rx → FIFO RX → APB.
// Một bộ NCO 16 bit tạo tick x16 chung cho bộ phát và bộ thu: tick khi bộ cộng tràn, tần số tick =
// f_clk * nco / 2^16, baud = tick / 16 = f_clk * nco / 2^20.
// =============================================================================
module uart
  import uart_reg_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Chân nối tiếp
    input  logic uart_rx_i,
    output logic uart_tx_o,

    // Ngắt mức (PLIC nguồn 1)
    output logic irq_o
);

  localparam int unsigned FifoDepth = 16;
  localparam int unsigned LvlW = $clog2(FifoDepth) + 1;  // 5 bit: mức 0..16

  uart_reg2hw_t reg2hw;
  uart_hw2reg_t hw2reg;

  // FIFO TX/RX
  logic tx_fifo_wready, tx_fifo_rvalid, tx_fifo_rready;
  logic [7:0] tx_fifo_rdata;
  logic [LvlW-1:0] tx_depth;
  logic rx_fifo_wready, rx_fifo_rvalid;
  logic [7:0] rx_fifo_rdata;
  logic [LvlW-1:0] rx_depth;

  /*AUTOLOGIC*/

  // ---------------------------------------------------------------------------
  // Khối thanh ghi (APB4)
  // ---------------------------------------------------------------------------
  /* uart_reg_top AUTO_TEMPLATE (
       .apb_\(.*\) (apb_\1[]),
       .reg2hw_o (reg2hw),
       .hw2reg_i (hw2reg),
     ); */
  uart_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  // ---------------------------------------------------------------------------
  // NCO: tick x16 mỗi lần tràn bộ cộng 16 bit (nco = 0: không tick)
  // ---------------------------------------------------------------------------
  logic [15:0] nco_acc_q, nco_acc_d;
  logic tick_x16;
  assign {tick_x16, nco_acc_d} = {1'b0, nco_acc_q} + {1'b0, reg2hw.ctrl_nco};

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) nco_acc_q <= '0;
    else nco_acc_q <= nco_acc_d;
  end

  // ---------------------------------------------------------------------------
  // Đường phát: FIFO TX → bộ phát
  // ---------------------------------------------------------------------------
  prim_fifo_sync #(
      .Width(8),
      .Depth(FifoDepth)
  ) u_tx_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (reg2hw.fifo_ctrl_txrst),
      .wvalid_i(reg2hw.wdata_data_qe),
      .wready_o(tx_fifo_wready),
      .wdata_i (reg2hw.wdata_data),
      .rvalid_o(tx_fifo_rvalid),
      .rready_i(tx_fifo_rready),
      .rdata_o (tx_fifo_rdata),
      .depth_o (tx_depth)
  );

  logic tx_idle;
  logic tx_line;

  /* uart_tx AUTO_TEMPLATE (
       .tick_x16_i (tick_x16),
       .en_i (reg2hw.ctrl_tx_en),
       .fifo_r\(.*\)_[io] (tx_fifo_r\1[]),
       .idle_o (tx_idle),
       .tx_o (tx_line),
     ); */
  uart_tx u_tx (
      /*AUTOINST*/
      // Outputs
      .fifo_rready_o  (tx_fifo_rready),  // Templated
      .idle_o   (tx_idle),   // Templated
      .tx_o   (tx_line),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_ni),
      .tick_x16_i  (tick_x16),   // Templated
      .en_i   (reg2hw.ctrl_tx_en),  // Templated
      .fifo_rvalid_i  (tx_fifo_rvalid),  // Templated
      .fifo_rdata_i  (tx_fifo_rdata[7:0])
  );  // Templated

  assign uart_tx_o = tx_line;

  // ---------------------------------------------------------------------------
  // Đường thu: chân (hoặc loopback) → bộ thu → FIFO RX
  // ---------------------------------------------------------------------------
  logic rx_line;
  logic rx_wvalid;
  logic [7:0] rx_wdata;
  logic rx_frame_err;
  logic rx_idle;

  assign rx_line = reg2hw.ctrl_loopback ? tx_line : uart_rx_i;

  /* uart_rx AUTO_TEMPLATE (
       .tick_x16_i (tick_x16),
       .en_i (reg2hw.ctrl_rx_en),
       .rx_i (rx_line),
       .wvalid_o (rx_wvalid),
       .wdata_o (rx_wdata),
       .frame_err_o (rx_frame_err),
       .idle_o (rx_idle),
     ); */
  uart_rx u_rx (
      /*AUTOINST*/
      // Outputs
      .wvalid_o  (rx_wvalid),   // Templated
      .wdata_o  (rx_wdata),   // Templated
      .frame_err_o  (rx_frame_err),   // Templated
      .idle_o   (rx_idle),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_ni),
      .tick_x16_i  (tick_x16),   // Templated
      .en_i   (reg2hw.ctrl_rx_en),  // Templated
      .rx_i   (rx_line)
  );  // Templated

  prim_fifo_sync #(
      .Width(8),
      .Depth(FifoDepth)
  ) u_rx_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (reg2hw.fifo_ctrl_rxrst),
      .wvalid_i(rx_wvalid),
      .wready_o(rx_fifo_wready),
      .wdata_i (rx_wdata),
      .rvalid_o(rx_fifo_rvalid),
      .rready_i(reg2hw.rdata_re),
      .rdata_o (rx_fifo_rdata),
      .depth_o (rx_depth)
  );

  // ---------------------------------------------------------------------------
  // Trạng thái và ngắt
  // ---------------------------------------------------------------------------
  assign hw2reg.status_txfull = (tx_depth == LvlW'(FifoDepth));
  assign hw2reg.status_txempty = (tx_depth == '0);
  assign hw2reg.status_txidle = (tx_depth == '0) && tx_idle;
  assign hw2reg.status_rxfull = (rx_depth == LvlW'(FifoDepth));
  assign hw2reg.status_rxempty = (rx_depth == '0);
  assign hw2reg.status_rxidle = rx_idle;
  assign hw2reg.rdata_data = rx_fifo_rvalid ? rx_fifo_rdata : 8'd0;
  assign hw2reg.fifo_status_txlvl = tx_depth;
  assign hw2reg.fifo_status_rxlvl = rx_depth;

  // Sự kiện mức: bit INTR_STATE được đặt lại mỗi cycle khi điều kiện còn đúng (D61)
  assign hw2reg.intr_state_tx_watermark_set = (tx_depth < reg2hw.fifo_ctrl_txilvl);
  assign hw2reg.intr_state_rx_watermark_set = (rx_depth >= reg2hw.fifo_ctrl_rxilvl);
  assign hw2reg.intr_state_tx_empty_set = (tx_depth == '0);
  // Sự kiện xung: byte nhận xong khi FIFO RX đầy; khung có bit stop sai
  assign hw2reg.intr_state_rx_overflow_set = rx_wvalid && !rx_fifo_wready;
  assign hw2reg.intr_state_rx_frame_err_set = rx_frame_err;

  // reg2hw.intr_state_* là giá trị bit đã chốt; irq_o là mức
  assign irq_o = (reg2hw.intr_state_tx_watermark && reg2hw.intr_enable_tx_watermark)
               || (reg2hw.intr_state_rx_watermark && reg2hw.intr_enable_rx_watermark)
               || (reg2hw.intr_state_tx_empty && reg2hw.intr_enable_tx_empty)
               || (reg2hw.intr_state_rx_overflow && reg2hw.intr_enable_rx_overflow)
               || (reg2hw.intr_state_rx_frame_err && reg2hw.intr_enable_rx_frame_err);

  // tx_fifo_wready chỉ dùng để nhận biết FIFO đầy qua mức; ghi khi đầy bị prim_fifo_sync bỏ (REQ-FUNC-007)
  logic unused_tx_wready;
  assign unused_tx_wready = tx_fifo_wready;

endmodule
