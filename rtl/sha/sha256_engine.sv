// =============================================================================
// sha256_engine.sv — sha256_padder + sha256_core + thanh ghi kết quả
//
// Nhận message dạng AXI4-Stream 32 bit (quy ước ở sha256_padder.sv), xuất digest
// cuối cùng của mỗi message qua handshake res_valid/res_ready.
//
// DOUBLE_BUF = 1: 65 cycle/block khi dữ liệu liên tục (padder ghép block kế tiếp
//   vào asm_q trong lúc lõi đang nén).
// DOUBLE_BUF = 0: không có bộ đệm ghép, word được nạp thẳng vào cửa sổ w của lõi
//   giữa hai lần nén → ~81 cycle/block, bớt 512 FF (ablation diện tích ↔ thông lượng).
// Giữa hai message có thể thêm vài cycle vì tối đa MỘT kết quả được phép chờ đọc
// (không cần FIFO kết quả trong engine).
// =============================================================================
module sha256_engine
  import sha256_pkg::*;
#(
  parameter bit DOUBLE_BUF = 1'b1
)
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
  logic         ld_en;
  logic [31:0]  ld_word;

  logic         core_in_valid, core_in_ready, core_out_valid, core_busy;
  logic [255:0] core_digest;

  sha256_padder #(.DOUBLE_BUF(DOUBLE_BUF)) u_padder (
    .clk, .rst_n,
    .s_tvalid, .s_tready, .s_tdata, .s_tkeep, .s_tlast, .s_init, .s_state, .s_len_off,
    .blk_valid, .blk_ready, .blk_data, .blk_init, .blk_state, .blk_last,
    .ld_ready (core_in_ready), .ld_en, .ld_word,
    .proto_err
  );

  // ---------------------------------------------------------------------------
  // Lõi chỉ chứa tối đa một block (nhận block mới đúng lúc block cũ ở S_FINAL),
  // nên chỉ cần một cờ "block trong lõi là block cuối".
  // Chỉ cho lõi nhận block cuối khi không còn kết quả nào đang chờ (pending = 0),
  // nhờ vậy res_* chỉ cần một thanh ghi.
  // ---------------------------------------------------------------------------
  logic cur_valid_q, cur_last_q;
  logic pending;     // còn block cuối trong lõi hoặc kết quả chưa được đọc
  assign pending = (cur_valid_q && cur_last_q) || res_valid;

  assign core_in_valid = blk_valid && !(blk_last && pending);
  assign blk_ready     = core_in_ready && !(blk_last && pending);

  sha256_core #(.LOAD_WORDS(!DOUBLE_BUF)) u_core (
    .clk, .rst_n,
    .in_valid (core_in_valid),
    .in_ready (core_in_ready),
    .in_block (blk_data),
    .in_init  (blk_init),
    .in_state (blk_state),
    .ld_en, .ld_word,
    .out_valid(core_out_valid),
    .digest   (core_digest),
    .busy     (core_busy)
  );

  logic push, pop;
  assign push = core_in_valid && core_in_ready;
  assign pop  = core_out_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cur_valid_q <= 1'b0;
      cur_last_q  <= 1'b0;
      res_valid   <= 1'b0;
      res_digest  <= '0;
    end else begin
      if (push) begin
        cur_valid_q <= 1'b1;
        cur_last_q  <= blk_last;
      end else if (pop) begin
        cur_valid_q <= 1'b0;
      end

      // thanh ghi kết quả: digest của lõi chỉ hợp lệ trong cycle out_valid
      if (pop && cur_last_q) begin
        res_valid  <= 1'b1;
        res_digest <= core_digest;
      end else if (res_ready) begin
        res_valid  <= 1'b0;
      end
    end
  end

  assign busy = core_busy || blk_valid || cur_valid_q || !s_tready;

endmodule
