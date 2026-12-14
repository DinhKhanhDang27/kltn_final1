// =============================================================================
// sha256_cluster_collect.sv — Thu kết quả từ các lane theo vòng tròn, FIFO kết quả, snapshot RES_*
//
// Tham chiếu: doc/SPEC.md (BLK-SHA256CL-001) REQ-FUNC-004, REQ-FUNC-007, REQ-PERF-002, D39, D40, D41.
//
// Con trỏ vòng tròn rr_q đi cùng thứ tự với lane_q của ingress (cùng reset/soft_rst về 0), nên kết quả
// vào FIFO đúng thứ tự chấp nhận job dù lane nào xong trước (INV-001). Chỉ nhận kết quả của lane rr_q.
//   - Job khóa (JobKeyIpad/JobKeyOpad): digest (trạng thái chuỗi) đi tới keyring, không vào FIFO kết quả.
//   - Còn lại: vào FIFO kết quả (đầy thì lane giữ kết quả và chờ).
//
// Lấy kết quả: đọc RES_META là pop (D40). Khối thanh ghi phát xung res_pop_i 1 cycle SAU lần đọc; dữ liệu
// RES_META lúc đọc lấy từ đầu FIFO (head_*_o). head_valid_q ghi lại FIFO có phần tử ở cycle đọc, nên một
// kết quả đến đúng sau lần đọc "rỗng" sẽ không bị pop mất. Khi pop, phần tử được chốt vào snap_o.
// =============================================================================
module sha256_cluster_collect
  import sha256_cluster_pkg::*;
#(
    parameter int unsigned NumCores = 4,
    parameter int unsigned ResFifoDepth = 16
) (
    input logic clk_i,
    input logic rst_ni,
    input logic soft_rst_i,

    // Từ các lane
    input  logic      [NumCores-1:0] lane_res_valid_i,
    output logic      [NumCores-1:0] lane_res_ready_o,
    input  lane_res_t [NumCores-1:0] lane_res_i,

    // Tới keyring (job khóa)
    output logic              key_res_valid_o,
    output job_kind_e         key_res_kind_o,
    output logic      [  1:0] key_res_slot_o,
    output logic      [255:0] key_res_digest_o,

    // Thống kê và điều khiển ingress
    output logic [31:0] blocks_add_o,  // số block của job vừa thu (0 nếu không thu)
    output logic        hmac_done_o,   // xung: kết quả của message HMAC vừa được thu

    // Phía thanh ghi
    input  logic       res_pop_i,     // = RES_META đọc (xung trễ 1 cycle)
    output logic       res_empty_o,
    output logic       res_full_o,
    output logic       res_avail_o,   // xung: có phần tử mới vào FIFO kết quả
    output res_entry_t head_o,
    output logic       head_valid_o,
    output res_entry_t snap_o
);

  localparam int unsigned LaneW = (NumCores > 1) ? $clog2(NumCores) : 1;

  logic      [LaneW-1:0] rr_q;
  logic      [LaneW-1:0] rr_d;

  lane_res_t             sel;
  logic                  sel_valid;
  logic                  is_key;
  logic                  fifo_wready;
  logic                  take;

  assign sel       = lane_res_i[rr_q];
  assign sel_valid = lane_res_valid_i[rr_q];
  assign is_key    = (sel.kind == JobKeyIpad) || (sel.kind == JobKeyOpad);
  assign take      = sel_valid && (is_key || fifo_wready);

  always_comb begin
    lane_res_ready_o = '0;
    if (take) lane_res_ready_o[rr_q] = 1'b1;
    rr_d = rr_q;
    if (take) begin
      if (rr_q == LaneW'(NumCores - 1)) rr_d = '0;
      else rr_d = rr_q + LaneW'(1);
    end
    if (soft_rst_i) rr_d = '0;
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) rr_q <= '0;
    else rr_q <= rr_d;
  end

  assign key_res_valid_o  = take && is_key;
  assign key_res_kind_o   = sel.kind;
  assign key_res_slot_o   = sel.slot;
  assign key_res_digest_o = sel.entry.digest;
  assign blocks_add_o     = take ? sel.blocks : 32'd0;
  assign hmac_done_o      = take && !is_key && sel.entry.hmac;

  // ---------------------------------------------------------------------------
  // FIFO kết quả
  // ---------------------------------------------------------------------------
  logic                                fifo_rvalid;
  res_entry_t                          fifo_rdata;
  logic                                fifo_pop;
  logic       [$clog2(ResFifoDepth):0] fifo_depth;
  logic                                head_valid_q;
  res_entry_t                          snap_q;

  prim_fifo_sync #(
      .Width(ResEntryWidth),
      .Depth(ResFifoDepth)
  ) u_res_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (soft_rst_i),
      .wvalid_i(take && !is_key),
      .wready_o(fifo_wready),
      .wdata_i (sel.entry),
      .rvalid_o(fifo_rvalid),
      .rready_i(fifo_pop),
      .rdata_o (fifo_rdata),
      .depth_o (fifo_depth)
  );

  assign fifo_pop = res_pop_i && head_valid_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      head_valid_q <= 1'b0;
      snap_q       <= '0;
    end else begin
      head_valid_q <= fifo_rvalid;
      if (soft_rst_i) snap_q <= '0;
      else if (fifo_pop) snap_q <= fifo_rdata;
    end
  end

  assign head_o       = fifo_rdata;
  assign head_valid_o = fifo_rvalid;
  assign snap_o       = snap_q;
  assign res_empty_o  = (fifo_depth == '0);
  assign res_full_o   = !fifo_wready;
  assign res_avail_o  = take && !is_key;

endmodule
