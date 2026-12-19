// =============================================================================
// axi_apb_bridge.sv — cầu AXI4 slave → APB4 requester, một giao dịch tại một thời điểm (D95)
//
// Tự viết cho đồ án. Dùng chung cho apb_interconnect_wrapper và cổng thanh ghi của DMA.
// - Chỉ giao dịch đơn (len = 0). Burst (len ≠ 0) KHÔNG truy cập APB: ghi nhận hết beat W rồi trả B = SLVERR;
//   đọc trả len + 1 beat R dữ liệu 0, mã SLVERR, rlast ở beat cuối.
// - Ghi: AW rồi W (W đến trước AW vẫn được giữ lại ở phía master, vì wready chỉ lên sau khi AW được nhận),
//   pstrb = wstrb. Đọc: pstrb = 0. pprot = awprot/arprot. pslverr → SLVERR trên B/R.
// - Một FSM cho cả ghi và đọc: khi cả AW và AR cùng chờ, luân phiên (không đói).
// - AXI: valid/payload phía AXI chỉ phụ thuộc trạng thái nội bộ nên ổn định tới khi ready. ID bắt tay lại ở B/R.
// =============================================================================
module axi_apb_bridge #(
    parameter int unsigned IdWidth = 4
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- AXI4 slave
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

    // ---- APB4 requester
    output apb_pkg::apb_req_t apb_req_o,
    input  apb_pkg::apb_rsp_t apb_rsp_i
);

  localparam logic [1:0] RespOkay   = 2'b00;
  localparam logic [1:0] RespSlvErr = 2'b10;

  typedef enum logic [2:0] {
    StIdle,
    StWData,   // chờ beat W (ghi); với burst: nuốt tới wlast
    StSetup,   // APB: psel = 1, penable = 0
    StAccess,  // APB: psel = 1, penable = 1, chờ pready
    StBResp,
    StRResp
  } state_e;

  state_e state_q;
  logic is_write_q, burst_q, err_q, last_was_write_q;
  logic [IdWidth-1:0] id_q;
  logic [31:0] addr_q, wdata_q, rdata_q;
  logic [3:0] strb_q;
  logic [2:0] prot_q;
  logic [7:0] len_q, beat_q;

  logic idle, grant_w, grant_r, aw_hs, ar_hs, w_hs, apb_done, r_hs, r_last;

  assign idle = (state_q == StIdle);
  // Luân phiên khi cả hai cùng chờ: ưu tiên bên không phải bên vừa phục vụ
  assign grant_w = s_awvalid_i && (!s_arvalid_i || !last_was_write_q);
  assign grant_r = s_arvalid_i && !grant_w;
  assign s_awready_o = idle && grant_w;
  assign s_arready_o = idle && grant_r;
  assign aw_hs = s_awvalid_i && s_awready_o;
  assign ar_hs = s_arvalid_i && s_arready_o;

  assign s_wready_o = (state_q == StWData);
  assign w_hs = s_wvalid_i && s_wready_o;
  assign apb_done = (state_q == StAccess) && apb_rsp_i.pready;

  // ---- APB
  always_comb begin
    apb_req_o         = '0;
    apb_req_o.psel    = (state_q == StSetup) || (state_q == StAccess);
    apb_req_o.penable = (state_q == StAccess);
    apb_req_o.pwrite  = is_write_q;
    apb_req_o.paddr   = addr_q;
    apb_req_o.pwdata  = wdata_q;
    apb_req_o.pstrb   = is_write_q ? strb_q : '0;
    apb_req_o.pprot   = prot_q;
  end

  // ---- B, R
  assign s_bvalid_o = (state_q == StBResp);
  assign s_bid_o = id_q;
  assign s_bresp_o = (burst_q || err_q) ? RespSlvErr : RespOkay;

  assign s_rvalid_o = (state_q == StRResp);
  assign s_rid_o = id_q;
  assign s_rdata_o = burst_q ? '0 : rdata_q;
  assign s_rresp_o = (burst_q || err_q) ? RespSlvErr : RespOkay;
  assign r_last = burst_q ? (beat_q == len_q) : 1'b1;
  assign s_rlast_o = r_last;
  assign r_hs = s_rvalid_o && s_rready_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q          <= StIdle;
      is_write_q       <= 1'b0;
      burst_q          <= 1'b0;
      err_q            <= 1'b0;
      last_was_write_q <= 1'b0;
      id_q             <= '0;
      addr_q           <= '0;
      wdata_q          <= '0;
      rdata_q          <= '0;
      strb_q           <= '0;
      prot_q           <= '0;
      len_q            <= '0;
      beat_q           <= '0;
    end else begin
      unique case (state_q)
        StIdle: begin
          if (aw_hs) begin
            state_q          <= StWData;
            is_write_q       <= 1'b1;
            last_was_write_q <= 1'b1;
            id_q             <= s_awid_i;
            addr_q           <= s_awaddr_i;
            prot_q           <= s_awprot_i;
            len_q            <= s_awlen_i;
            burst_q          <= (s_awlen_i != 8'd0);
            err_q            <= 1'b0;
            beat_q           <= '0;
          end else if (ar_hs) begin
            if (s_arlen_i != 8'd0) state_q <= StRResp;
            else state_q <= StSetup;
            is_write_q       <= 1'b0;
            last_was_write_q <= 1'b0;
            id_q             <= s_arid_i;
            addr_q           <= s_araddr_i;
            prot_q           <= s_arprot_i;
            len_q            <= s_arlen_i;
            burst_q          <= (s_arlen_i != 8'd0);
            err_q            <= 1'b0;
            beat_q           <= '0;
          end
        end
        StWData: begin
          if (w_hs) begin
            if (burst_q) begin
              if (s_wlast_i) state_q <= StBResp;  // burst: nuốt hết W, không truy cập APB
            end else begin
              wdata_q <= s_wdata_i;
              strb_q  <= s_wstrb_i;
              state_q <= StSetup;
            end
          end
        end
        StSetup: state_q <= StAccess;
        StAccess: begin
          if (apb_done) begin
            err_q   <= apb_rsp_i.pslverr;
            rdata_q <= apb_rsp_i.prdata;
            if (is_write_q) state_q <= StBResp;
            else state_q <= StRResp;
          end
        end
        StBResp: if (s_bvalid_o && s_bready_i) state_q <= StIdle;
        StRResp: begin
          if (r_hs) begin
            if (r_last) state_q <= StIdle;
            else beat_q <= beat_q + 8'd1;
          end
        end
        default: state_q <= StIdle;
      endcase
    end
  end

endmodule
