// =============================================================================
// axi_null_slave.sv — slave AXI4 "trống": mọi truy cập trả SLVERR, không treo bus
//
// Tác giả: Phạm Chí Đạt. Giữ chỗ cho slave chưa có IP (SDRAM, MAC) để bản đồ địa chỉ của top_fpga không đổi khi
// IP thật xuất hiện. Ghi: nhận AW, nuốt W tới wlast, trả B = SLVERR. Đọc: trả AxLEN + 1 beat R, dữ liệu 0,
// SLVERR, rlast ở beat cuối. Một giao dịch mỗi hướng tại một thời điểm.
// =============================================================================
module axi_null_slave #(
    parameter int unsigned IdWidth = 6
) (
    input logic clk_i,
    input logic rst_ni,

    input  logic               s_awvalid_i,
    output logic               s_awready_o,
    input  logic [IdWidth-1:0] s_awid_i,
    input  logic               s_wvalid_i,
    output logic               s_wready_o,
    input  logic               s_wlast_i,
    output logic               s_bvalid_o,
    input  logic               s_bready_i,
    output logic [IdWidth-1:0] s_bid_o,
    output logic [        1:0] s_bresp_o,
    input  logic               s_arvalid_i,
    output logic               s_arready_o,
    input  logic [IdWidth-1:0] s_arid_i,
    input  logic [        7:0] s_arlen_i,
    output logic               s_rvalid_o,
    input  logic               s_rready_i,
    output logic [IdWidth-1:0] s_rid_o,
    output logic [       31:0] s_rdata_o,
    output logic [        1:0] s_rresp_o,
    output logic               s_rlast_o
);

  localparam logic [1:0] RespSlvErr = 2'b10;

  // ---- Ghi
  typedef enum logic [1:0] {
    WIdle,
    WData,
    WResp
  } wstate_e;
  wstate_e w_q;
  logic [IdWidth-1:0] bid_q;

  assign s_awready_o = (w_q == WIdle);
  assign s_wready_o  = (w_q == WData);
  assign s_bvalid_o  = (w_q == WResp);
  assign s_bid_o     = bid_q;
  assign s_bresp_o   = RespSlvErr;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      w_q   <= WIdle;
      bid_q <= '0;
    end else begin
      unique case (w_q)
        WIdle:
        if (s_awvalid_i) begin
          bid_q <= s_awid_i;
          w_q   <= WData;
        end
        WData:   if (s_wvalid_i && s_wlast_i) w_q <= WResp;
        WResp:   if (s_bready_i) w_q <= WIdle;
        default: w_q <= WIdle;
      endcase
    end
  end

  // ---- Đọc
  logic r_busy_q;
  logic [IdWidth-1:0] rid_q;
  logic [7:0] rleft_q;

  assign s_arready_o = !r_busy_q;
  assign s_rvalid_o  = r_busy_q;
  assign s_rid_o     = rid_q;
  assign s_rdata_o   = 32'h0;
  assign s_rresp_o   = RespSlvErr;
  assign s_rlast_o   = (rleft_q == 8'h0);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      r_busy_q <= 1'b0;
      rid_q    <= '0;
      rleft_q  <= '0;
    end else if (!r_busy_q) begin
      if (s_arvalid_i) begin
        r_busy_q <= 1'b1;
        rid_q    <= s_arid_i;
        rleft_q  <= s_arlen_i;
      end
    end else if (s_rready_i) begin
      if (rleft_q == 8'h0) r_busy_q <= 1'b0;
      else rleft_q <= rleft_q - 8'h1;
    end
  end

endmodule
