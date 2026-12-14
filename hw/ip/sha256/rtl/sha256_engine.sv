// =============================================================================
// sha256_engine.sv — sha256_padder + sha256_core + thanh ghi kết quả
//
// Nhận message dạng AXI4-Stream 32 bit (quy ước ở sha256_padder.sv), xuất digest
// cuối cùng của mỗi message qua handshake res_valid_o/res_ready_i.
//
// DoubleBuf = 1: 65 cycle/block khi dữ liệu liên tục (padder ghép block kế tiếp
//   vào asm_q trong lúc lõi đang nén).
// DoubleBuf = 0: không có bộ đệm ghép, word được nạp thẳng vào cửa sổ w của lõi
//   giữa hai lần nén → ~81 cycle/block, bớt 512 FF (ablation diện tích ↔ thông lượng).
// Giữa hai message có thể thêm vài cycle vì tối đa MỘT kết quả được phép chờ đọc
// (không cần FIFO kết quả trong engine).
//
// Phần nối instance được sinh bằng Emacs verilog-mode (AUTOINST/AUTOLOGIC), chạy util/vauto.sh
// sau khi đổi cổng. Không sửa tay giữa "Beginning of automatic" và "End of automatics".
// D22 (2026-12-14): đổi tên theo guide (lowRISC); hành vi giữ nguyên.
// =============================================================================
module sha256_engine
  import sha256_pkg::*;
#(
    parameter bit DoubleBuf = 1'b1
) (
    input logic clk_i,
    input logic rst_ni,

    // Message vào (AXI4-Stream + kênh phụ lấy ở beat đầu)
    input  logic          msg_tvalid_i,
    output logic          msg_tready_o,
    input  logic  [ 31:0] msg_tdata_i,
    input  logic  [  3:0] msg_tkeep_i,
    input  logic          msg_tlast_i,
    input  init_e         msg_init_i,
    input  logic          msg_nopad_i,
    input  logic  [255:0] msg_state_i,
    input  logic  [  7:0] msg_len_off_i,

    // Kết quả
    output logic         res_valid_o,
    input  logic         res_ready_i,
    output logic [255:0] res_digest_o,

    output logic busy_o,
    output logic proto_err_o
);

  /*AUTOLOGIC*/
  // Beginning of automatic wires (for undeclared instantiated-module outputs)
  logic [511:0] blk_data;  // From u_padder of sha256_padder.v
  init_e blk_init;  // From u_padder of sha256_padder.v
  logic blk_last;  // From u_padder of sha256_padder.v
  logic [255:0] blk_state;  // From u_padder of sha256_padder.v
  logic blk_valid;  // From u_padder of sha256_padder.v
  logic core_blk_ready;  // From u_core of sha256_core.v
  logic core_busy;  // From u_core of sha256_core.v
  logic [255:0] core_digest;  // From u_core of sha256_core.v
  logic core_digest_valid;  // From u_core of sha256_core.v
  logic ld_en;  // From u_padder of sha256_padder.v
  logic [31:0] ld_word;  // From u_padder of sha256_padder.v
  // End of automatics

  // Tín hiệu bắt tay giữa padder và lõi có chặn block cuối (khai báo trước khi dùng ở u_padder)
  logic core_blk_valid, blk_ready;

  /* sha256_padder AUTO_TEMPLATE (
       .blk_ready_i (blk_ready),
       .ld_ready_i  (core_blk_ready),
       .blk_\(.*\)_o (blk_\1[]),
       .ld_\(.*\)_o  (ld_\1[]),
     ); */
  sha256_padder #(
      /*AUTOINSTPARAM*/
      // Parameters
      .DoubleBuf(DoubleBuf)
  ) u_padder (
      /*AUTOINST*/
      // Outputs
      .msg_tready_o(msg_tready_o),
      .blk_valid_o(blk_valid),  // Templated
      .blk_data_o(blk_data[511:0]),  // Templated
      .blk_init_o(blk_init),  // Templated
      .blk_state_o(blk_state[255:0]),  // Templated
      .blk_last_o(blk_last),  // Templated
      .ld_en_o(ld_en),  // Templated
      .ld_word_o(ld_word[31:0]),  // Templated
      .proto_err_o(proto_err_o),
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .msg_tvalid_i(msg_tvalid_i),
      .msg_tdata_i(msg_tdata_i[31:0]),
      .msg_tkeep_i(msg_tkeep_i[3:0]),
      .msg_tlast_i(msg_tlast_i),
      .msg_init_i(msg_init_i),
      .msg_nopad_i(msg_nopad_i),
      .msg_state_i(msg_state_i[255:0]),
      .msg_len_off_i(msg_len_off_i[7:0]),
      .blk_ready_i(blk_ready),  // Templated
      .ld_ready_i(core_blk_ready)
  );  // Templated

  // ---------------------------------------------------------------------------
  // Lõi chỉ chứa tối đa một block (nhận block mới đúng lúc block cũ ở StFinal),
  // nên chỉ cần một cờ "block trong lõi là block cuối".
  // Chỉ cho lõi nhận block cuối khi không còn kết quả nào đang chờ (pending = 0),
  // nhờ vậy kết quả chỉ cần một thanh ghi.
  // ---------------------------------------------------------------------------
  logic cur_valid_q, cur_last_q;
  logic pending;  // còn block cuối trong lõi hoặc kết quả chưa được đọc
  assign pending        = (cur_valid_q && cur_last_q) || res_valid_o;

  assign core_blk_valid = blk_valid && !(blk_last && pending);
  assign blk_ready      = core_blk_ready && !(blk_last && pending);

  // Tham số nối theo tên (không qua template): verilog-mode đặt comment "// Templated" ngay sau
  // tham số được template, comment đó nuốt mất "u_core (" ở cùng dòng.
  localparam bit LoadWords = !DoubleBuf;

  /* sha256_core AUTO_TEMPLATE (
       .blk_valid_i    (core_blk_valid),
       .blk_ready_o    (core_blk_ready),
       .digest_valid_o (core_digest_valid),
       .digest_o       (core_digest[]),
       .busy_o         (core_busy),
       .blk_\(.*\)_i   (blk_\1[]),
       .ld_\(.*\)_i    (ld_\1[]),
     ); */
  sha256_core #(
      /*AUTOINSTPARAM*/
      // Parameters
      .LoadWords(LoadWords)
  ) u_core (
      /*AUTOINST*/
      // Outputs
      .blk_ready_o(core_blk_ready),  // Templated
      .digest_valid_o(core_digest_valid),  // Templated
      .digest_o(core_digest[255:0]),  // Templated
      .busy_o(core_busy),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .blk_valid_i(core_blk_valid),  // Templated
      .blk_data_i(blk_data[511:0]),  // Templated
      .blk_init_i(blk_init),  // Templated
      .blk_state_i(blk_state[255:0]),  // Templated
      .ld_en_i(ld_en),  // Templated
      .ld_word_i(ld_word[31:0])
  );  // Templated

  logic push, pop;
  assign push = core_blk_valid && core_blk_ready;
  assign pop  = core_digest_valid;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      cur_valid_q  <= 1'b0;
      cur_last_q   <= 1'b0;
      res_valid_o  <= 1'b0;
      res_digest_o <= '0;
    end else begin
      if (push) begin
        cur_valid_q <= 1'b1;
        cur_last_q  <= blk_last;
      end else if (pop) begin
        cur_valid_q <= 1'b0;
      end

      // thanh ghi kết quả: digest của lõi chỉ hợp lệ trong cycle digest_valid
      if (pop && cur_last_q) begin
        res_valid_o  <= 1'b1;
        res_digest_o <= core_digest;
      end else if (res_ready_i) begin
        res_valid_o <= 1'b0;
      end
    end
  end

  assign busy_o = core_busy || blk_valid || cur_valid_q || !msg_tready_o;

endmodule
