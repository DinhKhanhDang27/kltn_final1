// =============================================================================
// axi_xbar_mux.sv — phía một slave của axi_xbar: gộp NumMasters master vào một slave (D93)
//
// - AW và AR: một prim_arb_rr mỗi kênh (round-robin, ack = bắt tay). ID phía slave = {chỉ số master, ID master}
//   nên độ rộng ID phía slave = IdWidth + $clog2(NumMasters).
// - W: theo thứ tự AW. Một hàng đợi chỉ số master (đẩy khi AW bắt tay, lấy ra khi beat W cuối bắt tay)
//   cho biết master nào được gửi W. AW chỉ được nhận khi hàng đợi chưa đầy (sâu NumMasters * MaxOutstanding).
// - B và R: định tuyến theo các bit ID cao (chỉ số master), không phân xử. Bó B/R phát chung, valid riêng từng master.
// =============================================================================
module axi_xbar_mux
  import axi_xbar_pkg::*;
#(
    parameter int unsigned NumMasters = 1,
    parameter int unsigned IdWidth = 1,
    parameter int unsigned MaxOutstanding = 1,
    localparam int unsigned MstWidth = $clog2(NumMasters),
    localparam int unsigned ArbIdxWidth = (NumMasters > 1) ? $clog2(NumMasters) : 1,
    localparam int unsigned AxWidth = IdWidth + AxFieldsWidth,
    localparam int unsigned AxSlvWidth = AxWidth + MstWidth,
    localparam int unsigned BWidth = IdWidth + BFieldsWidth,
    localparam int unsigned BSlvWidth = BWidth + MstWidth,
    localparam int unsigned RWidth = IdWidth + RFieldsWidth,
    localparam int unsigned RSlvWidth = RWidth + MstWidth
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- phía master (đã qua demux)
    input  logic [NumMasters-1:0]                   aw_valid_i,
    output logic [NumMasters-1:0]                   aw_ready_o,
    input  logic [NumMasters-1:0][     AxWidth-1:0] aw_i,
    input  logic [NumMasters-1:0]                   w_valid_i,
    output logic [NumMasters-1:0]                   w_ready_o,
    input  logic [NumMasters-1:0][WBundleWidth-1:0] w_i,
    output logic [NumMasters-1:0]                   b_valid_o,
    input  logic [NumMasters-1:0]                   b_ready_i,
    output logic [    BWidth-1:0]                   b_o,
    input  logic [NumMasters-1:0]                   ar_valid_i,
    output logic [NumMasters-1:0]                   ar_ready_o,
    input  logic [NumMasters-1:0][     AxWidth-1:0] ar_i,
    output logic [NumMasters-1:0]                   r_valid_o,
    input  logic [NumMasters-1:0]                   r_ready_i,
    output logic [    RWidth-1:0]                   r_o,

    // ---- phía slave
    output logic                    m_aw_valid_o,
    input  logic                    m_aw_ready_i,
    output logic [  AxSlvWidth-1:0] m_aw_o,
    output logic                    m_w_valid_o,
    input  logic                    m_w_ready_i,
    output logic [WBundleWidth-1:0] m_w_o,
    input  logic                    m_b_valid_i,
    output logic                    m_b_ready_o,
    input  logic [   BSlvWidth-1:0] m_b_i,
    output logic                    m_ar_valid_o,
    input  logic                    m_ar_ready_i,
    output logic [  AxSlvWidth-1:0] m_ar_o,
    input  logic                    m_r_valid_i,
    output logic                    m_r_ready_o,
    input  logic [   RSlvWidth-1:0] m_r_i
);

  // ---- AW
  logic [NumMasters-1:0] aw_req, aw_gnt;
  logic [ArbIdxWidth-1:0] aw_idx;
  logic aw_vld, aw_hs, wq_full, wq_empty;
  // AXI: sau khi valid lên mà chưa có ready, valid và payload phải giữ nguyên. Khi chưa ready, khóa quyền cho bên đang
  // được cấp (lock_i) để bên khác đến sau không cướp quyền; last_q cập nhật mỗi cycle có cấp (ack_i = valid).
  logic aw_hold_q;
  logic [ArbIdxWidth-1:0] wq_head;

  assign aw_req = aw_valid_i & {NumMasters{!wq_full}};
  assign aw_hs  = m_aw_valid_o && m_aw_ready_i;

  prim_arb_rr #(
      .N(NumMasters)
  ) u_arb_aw (
      .clk_i,
      .rst_ni,
      .req_i (aw_req),
      .lock_i(aw_hold_q),
      .ack_i (m_aw_valid_o),
      .gnt_o (aw_gnt),
      .idx_o (aw_idx),
      .vld_o (aw_vld)
  );

  assign m_aw_valid_o = aw_vld;
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) aw_hold_q <= 1'b0;
    else aw_hold_q <= m_aw_valid_o && !m_aw_ready_i;
  end
  assign aw_ready_o = aw_gnt & {NumMasters{m_aw_ready_i}};
  if (MstWidth > 0) begin : g_aw_id
    assign m_aw_o = {aw_idx[MstWidth-1:0], aw_i[aw_idx]};
  end else begin : g_aw_noid
    assign m_aw_o = aw_i[0];
  end

  // ---- W: theo thứ tự AW
  logic w_hs_last;

  axi_xbar_idxq #(
      .Width(ArbIdxWidth),
      .Depth(NumMasters * MaxOutstanding)
  ) u_wq (
      .clk_i,
      .rst_ni,
      .push_i     (aw_hs),
      .push_data_i(aw_idx),
      .pop_i      (w_hs_last),
      .head_o     (wq_head),
      .empty_o    (wq_empty),
      .full_o     (wq_full)
  );

  assign m_w_valid_o = !wq_empty && w_valid_i[wq_head];
  assign m_w_o = w_i[wq_head];
  assign w_hs_last = m_w_valid_o && m_w_ready_i && m_w_o[0];
  always_comb begin
    for (int unsigned m = 0; m < NumMasters; m++) begin
      w_ready_o[m] = !wq_empty && (wq_head == ArbIdxWidth'(m)) && m_w_ready_i;
    end
  end

  // ---- B: định tuyến theo chỉ số master trong ID
  logic [ArbIdxWidth-1:0] b_idx, r_idx;
  if (MstWidth > 0) begin : g_resp_idx
    assign b_idx = m_b_i[BSlvWidth-1-:MstWidth];
    assign r_idx = m_r_i[RSlvWidth-1-:MstWidth];
  end else begin : g_resp_noidx
    assign b_idx = '0;
    assign r_idx = '0;
  end
  assign b_o = m_b_i[BWidth-1:0];
  assign r_o = m_r_i[RWidth-1:0];
  // ready phụ thuộc chỉ số trong ID (payload của slave): gate bằng valid để X của slave chưa hợp lệ không lan ra
  assign m_b_ready_o = m_b_valid_i && b_ready_i[b_idx];
  assign m_r_ready_o = m_r_valid_i && r_ready_i[r_idx];
  always_comb begin
    for (int unsigned m = 0; m < NumMasters; m++) begin
      b_valid_o[m] = m_b_valid_i && (b_idx == ArbIdxWidth'(m));
      r_valid_o[m] = m_r_valid_i && (r_idx == ArbIdxWidth'(m));
    end
  end

  // ---- AR
  logic [ NumMasters-1:0] ar_gnt;
  logic [ArbIdxWidth-1:0] ar_idx;
  logic ar_vld, ar_hold_q;

  prim_arb_rr #(
      .N(NumMasters)
  ) u_arb_ar (
      .clk_i,
      .rst_ni,
      .req_i (ar_valid_i),
      .lock_i(ar_hold_q),
      .ack_i (m_ar_valid_o),
      .gnt_o (ar_gnt),
      .idx_o (ar_idx),
      .vld_o (ar_vld)
  );

  assign m_ar_valid_o = ar_vld;
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) ar_hold_q <= 1'b0;
    else ar_hold_q <= m_ar_valid_o && !m_ar_ready_i;
  end
  assign ar_ready_o = ar_gnt & {NumMasters{m_ar_ready_i}};
  if (MstWidth > 0) begin : g_ar_id
    assign m_ar_o = {ar_idx[MstWidth-1:0], ar_i[ar_idx]};
  end else begin : g_ar_noid
    assign m_ar_o = ar_i[0];
  end

endmodule
