// =============================================================================
// obi_axi_bridge.sv — cầu OBI (giao diện bộ nhớ của Ibex) → AXI4 master, một giao dịch mỗi lúc (D84)
//
// Tự viết cho đồ án. Dùng hai bản: cổng lệnh (chỉ đọc, we_i = 0) và cổng dữ liệu của Ibex.
// - Giao diện OBI của Ibex: req_i/gnt_o, addr_i, we_i, be_i, wdata_i; phản hồi rvalid_o (một cycle) cùng rdata_o, err_o,
//   theo đúng thứ tự yêu cầu.
// - gnt_o = req_i khi rảnh (không có giao dịch outstanding) — tổ hợp từ req_i, Ibex cho phép. Sau gnt_o, cầu chốt
//   yêu cầu và phát AXI: đọc = AR (len 0, size 2, INCR) rồi chờ R; ghi = AW và W (độc lập nhau) rồi chờ B.
// - Phản hồi OBI phát tổ hợp ngay cycle R (hoặc B) bắt tay: rvalid_o = rvalid (hoặc bvalid), err_o = (resp ≠ OKAY).
// - ID AXI cố định AxiId; AxProt cố định AxProt (lệnh: 3'b100, dữ liệu: 3'b000).
// =============================================================================
module obi_axi_bridge #(
    parameter int unsigned IdWidth = 4,
    parameter logic [IdWidth-1:0] AxiId = '0,
    parameter logic [2:0] AxProt = 3'b000
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- OBI slave (nối vào Ibex)
    input  logic        req_i,
    output logic        gnt_o,
    input  logic [31:0] addr_i,
    input  logic        we_i,
    input  logic [ 3:0] be_i,
    input  logic [31:0] wdata_i,
    output logic        rvalid_o,
    output logic [31:0] rdata_o,
    output logic        err_o,

    // ---- AXI4 master (nối vào crossbar)
    output logic               m_awvalid_o,
    input  logic               m_awready_i,
    output logic [IdWidth-1:0] m_awid_o,
    output logic [       31:0] m_awaddr_o,
    output logic [        7:0] m_awlen_o,
    output logic [        2:0] m_awsize_o,
    output logic [        1:0] m_awburst_o,
    output logic [        2:0] m_awprot_o,
    output logic               m_wvalid_o,
    input  logic               m_wready_i,
    output logic [       31:0] m_wdata_o,
    output logic [        3:0] m_wstrb_o,
    output logic               m_wlast_o,
    input  logic               m_bvalid_i,
    output logic               m_bready_o,
    input  logic [        1:0] m_bresp_i,
    output logic               m_arvalid_o,
    input  logic               m_arready_i,
    output logic [IdWidth-1:0] m_arid_o,
    output logic [       31:0] m_araddr_o,
    output logic [        7:0] m_arlen_o,
    output logic [        2:0] m_arsize_o,
    output logic [        1:0] m_arburst_o,
    output logic [        2:0] m_arprot_o,
    input  logic               m_rvalid_i,
    output logic               m_rready_o,
    input  logic [       31:0] m_rdata_i,
    input  logic [        1:0] m_rresp_i
);

  typedef enum logic [1:0] {
    StIdle,
    StRead,  // AR phát, chờ R
    StWrite  // AW và W phát, chờ B
  } state_e;

  state_e state_q;
  logic [31:0] addr_q, wdata_q;
  logic [3:0] be_q;
  logic aw_done_q, w_done_q, ar_done_q;

  assign gnt_o = req_i && (state_q == StIdle);

  // ---- AXI phát
  assign m_awid_o = AxiId;
  assign m_awaddr_o = addr_q;
  assign m_awlen_o = 8'd0;
  assign m_awsize_o = 3'd2;
  assign m_awburst_o = 2'b01;
  assign m_awprot_o = AxProt;
  assign m_awvalid_o = (state_q == StWrite) && !aw_done_q;
  assign m_wvalid_o = (state_q == StWrite) && !w_done_q;
  assign m_wdata_o = wdata_q;
  assign m_wstrb_o = be_q;
  assign m_wlast_o = 1'b1;
  assign m_bready_o = (state_q == StWrite);

  assign m_arid_o = AxiId;
  assign m_araddr_o = addr_q;
  assign m_arlen_o = 8'd0;
  assign m_arsize_o = 3'd2;
  assign m_arburst_o = 2'b01;
  assign m_arprot_o = AxProt;
  assign m_arvalid_o = (state_q == StRead) && !ar_done_q;
  assign m_rready_o = (state_q == StRead);

  // ---- Phản hồi OBI (tổ hợp, đúng một cycle khi R hoặc B bắt tay)
  logic r_hs, b_hs;
  assign r_hs = m_rvalid_i && m_rready_o;
  assign b_hs = m_bvalid_i && m_bready_o;
  assign rvalid_o = r_hs || b_hs;
  assign rdata_o = r_hs ? m_rdata_i : 32'd0;
  assign err_o = r_hs ? (m_rresp_i != 2'b00) : (b_hs && (m_bresp_i != 2'b00));

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q   <= StIdle;
      addr_q    <= '0;
      wdata_q   <= '0;
      be_q      <= '0;
      aw_done_q <= 1'b0;
      w_done_q  <= 1'b0;
      ar_done_q <= 1'b0;
    end else begin
      unique case (state_q)
        StIdle: begin
          if (gnt_o) begin
            addr_q    <= addr_i;
            wdata_q   <= wdata_i;
            be_q      <= be_i;
            aw_done_q <= 1'b0;
            w_done_q  <= 1'b0;
            ar_done_q <= 1'b0;
            if (we_i) state_q <= StWrite;
            else state_q <= StRead;
          end
        end
        StRead: begin
          if (m_arvalid_o && m_arready_i) ar_done_q <= 1'b1;
          if (r_hs) state_q <= StIdle;
        end
        StWrite: begin
          if (m_awvalid_o && m_awready_i) aw_done_q <= 1'b1;
          if (m_wvalid_o && m_wready_i) w_done_q <= 1'b1;
          if (b_hs) state_q <= StIdle;
        end
        default: state_q <= StIdle;
      endcase
    end
  end

endmodule
