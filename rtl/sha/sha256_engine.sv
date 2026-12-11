// =============================================================================
// sha256_engine.sv — sha256_padder + sha256_core + thanh ghi kết quả
//
// Nhận message dạng AXI4-Stream 32 bit (quy ước ở sha256_padder.sv), xuất digest
// cuối cùng của mỗi message qua handshake res_valid/res_ready.
//
// Thông lượng khi dữ liệu liên tục: 65 cycle/block (padder ghép block kế tiếp
// trong lúc lõi đang nén). Giữa hai message có thể thêm vài cycle vì tối đa
// MỘT kết quả được phép chờ đọc (không cần FIFO kết quả trong engine).
// =============================================================================
module sha256_engine
  import sha256_pkg::*;
(
  input  logic         clk,
  input  logic         rst_n,

  input  logic         s_tvalid,
  output logic         s_tready,
  input  logic [31:0]  s_tdata,
  input  logic [3:0]   s_tkeep,
  input  logic         s_tlast,
  input  init_e        s_init,
  input  logic [255:0] s_state,
  input  logic [7:0]   s_len_off,

  output logic         res_valid,
  input  logic         res_ready,
  output logic [255:0] res_digest,

  output logic         busy,
  output logic         proto_err
);

  logic         blk_valid, blk_ready, blk_last;
  logic [511:0] blk_data;
  init_e        blk_init;
  logic [255:0] blk_state;

  sha256_padder u_padder (
    .clk, .rst_n,
    .s_tvalid, .s_tready, .s_tdata, .s_tkeep, .s_tlast, .s_init, .s_state, .s_len_off,
    .blk_valid, .blk_ready, .blk_data, .blk_init, .blk_state, .blk_last,
    .proto_err
  );

  // ---------------------------------------------------------------------------
  // Theo dõi block cuối đang nằm trong lõi.
  // Lõi xử lý tuần tự: kết quả block k ra (out_valid) sau khi block k+1 có thể
  // đã được nhận → hàng đợi 2 phần tử cho cờ "last".
  // Chỉ cho lõi nhận block cuối khi không còn kết quả nào đang chờ (pending = 0),
  // nhờ vậy res_* chỉ cần một thanh ghi.
  // ---------------------------------------------------------------------------
  logic         core_in_valid, core_in_ready, core_out_valid, core_busy;
  logic [255:0] core_digest;

  logic [1:0] lq_q;        // cờ last của các block trong lõi, lq_q[0] = block cũ nhất
  logic [1:0] lq_cnt;
  logic [1:0] last_inflight;
  logic       pending;     // còn block cuối trong lõi hoặc kết quả chưa được đọc

  always_comb begin
    last_inflight = 2'd0;
    if (lq_cnt > 2'd0 && lq_q[0]) last_inflight = last_inflight + 2'd1;
    if (lq_cnt > 2'd1 && lq_q[1]) last_inflight = last_inflight + 2'd1;
  end
  assign pending = (last_inflight != 2'd0) || res_valid;

  assign core_in_valid = blk_valid && !(blk_last && pending);
  assign blk_ready     = core_in_ready && !(blk_last && pending);

  sha256_core u_core (
    .clk, .rst_n,
    .in_valid (core_in_valid),
    .in_ready (core_in_ready),
    .in_block (blk_data),
    .in_init  (blk_init),
    .in_state (blk_state),
    .out_valid(core_out_valid),
    .digest   (core_digest),
    .busy     (core_busy)
  );

  logic push, pop;
  assign push = core_in_valid && core_in_ready;
  assign pop  = core_out_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      lq_q       <= '0;
      lq_cnt     <= '0;
      res_valid  <= 1'b0;
      res_digest <= '0;
    end else begin
      // hàng đợi cờ last
      unique case ({push, pop})
        2'b10: begin lq_q[lq_cnt[0]] <= blk_last; lq_cnt <= lq_cnt + 2'd1; end
        2'b01: begin lq_q <= {1'b0, lq_q[1]};     lq_cnt <= lq_cnt - 2'd1; end
        2'b11: begin
          if (lq_cnt == 2'd1) lq_q[0] <= blk_last;
          else                lq_q    <= {blk_last, lq_q[1]};
        end
        default: ;
      endcase

      // thanh ghi kết quả
      if (pop && lq_q[0]) begin
        res_valid  <= 1'b1;
        res_digest <= core_digest;
      end else if (res_ready) begin
        res_valid  <= 1'b0;
      end
    end
  end

  assign busy = core_busy || blk_valid || (lq_cnt != 2'd0) || !s_tready;

endmodule
