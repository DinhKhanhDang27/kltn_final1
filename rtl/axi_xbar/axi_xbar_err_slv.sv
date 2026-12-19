// =============================================================================
// axi_xbar_err_slv.sv — slave lỗi nội bộ của axi_xbar (D93)
//
// Nhận giao dịch tới địa chỉ trống (DECERR) hoặc burst khi BurstEn = 0 (SLVERR). Ghi: nhận hết beat W
// của giao dịch rồi trả một B với mã lỗi; không ghi vào đâu cả. Đọc: trả len + 1 beat R dữ liệu 0,
// rlast ở beat cuối, mã lỗi trên mọi beat. Số giao dịch outstanding tối đa là Depth (do demux giới hạn).
// =============================================================================
module axi_xbar_err_slv #(
    parameter int unsigned IdWidth = 1,
    parameter int unsigned Depth   = 1
) (
    input logic clk_i,
    input logic rst_ni,

    input  logic               aw_valid_i,
    output logic               aw_ready_o,
    input  logic [IdWidth-1:0] aw_id_i,
    input  logic [        1:0] aw_resp_i,

    input  logic w_valid_i,
    output logic w_ready_o,
    input  logic w_last_i,

    output logic               b_valid_o,
    input  logic               b_ready_i,
    output logic [IdWidth-1:0] b_id_o,
    output logic [        1:0] b_resp_o,

    input  logic               ar_valid_i,
    output logic               ar_ready_o,
    input  logic [IdWidth-1:0] ar_id_i,
    input  logic [        7:0] ar_len_i,
    input  logic [        1:0] ar_resp_i,

    output logic               r_valid_o,
    input  logic               r_ready_i,
    output logic [IdWidth-1:0] r_id_o,
    output logic [        1:0] r_resp_o,
    output logic               r_last_o
);

  // ---- Ghi
  logic [IdWidth+1:0] awq_head;
  logic awq_empty, awq_full, wdone_q;

  axi_xbar_idxq #(
      .Width(IdWidth + 2),
      .Depth(Depth)
  ) u_awq (
      .clk_i,
      .rst_ni,
      .push_i     (aw_valid_i && aw_ready_o),
      .push_data_i({aw_id_i, aw_resp_i}),
      .pop_i      (b_valid_o && b_ready_i),
      .head_o     (awq_head),
      .empty_o    (awq_empty),
      .full_o     (awq_full)
  );

  assign aw_ready_o = !awq_full;
  assign w_ready_o = !awq_empty && !wdone_q;
  assign b_valid_o = wdone_q;
  assign {b_id_o, b_resp_o} = awq_head;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) wdone_q <= 1'b0;
    else if (w_valid_i && w_ready_o && w_last_i) wdone_q <= 1'b1;
    else if (b_valid_o && b_ready_i) wdone_q <= 1'b0;
  end

  // ---- Đọc
  logic [IdWidth+9:0] arq_head;
  logic arq_empty, arq_full;
  logic [7:0] rcnt_q, head_len;
  logic r_hs;

  axi_xbar_idxq #(
      .Width(IdWidth + 10),
      .Depth(Depth)
  ) u_arq (
      .clk_i,
      .rst_ni,
      .push_i     (ar_valid_i && ar_ready_o),
      .push_data_i({ar_id_i, ar_len_i, ar_resp_i}),
      .pop_i      (r_hs && r_last_o),
      .head_o     (arq_head),
      .empty_o    (arq_empty),
      .full_o     (arq_full)
  );

  assign ar_ready_o = !arq_full;
  assign r_valid_o = !arq_empty;
  assign {r_id_o, head_len, r_resp_o} = arq_head;
  assign r_last_o = (rcnt_q == head_len);
  assign r_hs = r_valid_o && r_ready_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) rcnt_q <= '0;
    else if (r_hs) rcnt_q <= r_last_o ? 8'd0 : rcnt_q + 8'd1;
  end

endmodule
