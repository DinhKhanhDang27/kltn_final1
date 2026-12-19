// =============================================================================
// sha256_padder.sv — AXI4-Stream (32 bit, byte) → block 512 bit đã padding
//
// Tham chiếu: NIST FIPS 180-4 §5.1.1 (padding), §5.2.1 (chia block)
//
// Quy ước AXIS (spec §3.4):
//   - Byte đầu tiên của beat nằm ở msg_tdata_i[31:24] (big-endian, đúng thứ tự mạng).
//     msg_tkeep_i[3] ứng với msg_tdata_i[31:24].
//   - Beat không phải cuối: tkeep phải = 4'b1111.
//   - Beat cuối (tlast=1): tkeep dồn trái: 0000 / 1000 / 1100 / 1110 / 1111.
//     Message rỗng = 1 beat có tlast=1, tkeep=0000.
//   - Kênh phụ msg_init_i / msg_state_i / msg_len_off_i được lấy mẫu ở beat ĐẦU của message
//     (giống tuser): InitIv cho SHA-256 thường; InitLoad + trạng thái ipad/opad
//     + len_off = 64 cho HMAC (độ dài tính cả block K⊕ipad đã nén trước).
//   - msg_nopad_i (lấy ở beat đầu, D39): chế độ RAW — message đúng 16 word (64 byte), KHÔNG padding,
//     block duy nhất được đánh dấu là block cuối nên digest = trạng thái chuỗi sau khi nén block đó.
//     Dùng để keyring tính trạng thái ipad/opad (K⊕ipad / K⊕opad, init = InitIv) mà key không ra
//     khỏi phần cứng. Độ dài message RAW cố định 16 word; tlast chỉ được kiểm: phải ở word thứ 16,
//     mọi tkeep phải 1111, sai thì proto_err_o (block vẫn đóng sau 16 word).
//   - Vi phạm quy ước → proto_err_o (xung 1 cycle), byte vẫn được xử lý như tkeep dồn trái.
//
// Padder sinh một dòng word 32 bit: dữ liệu → 0x80 → 0…0 → độ dài 64 bit (2 word),
// mỗi cycle tối đa một word, đếm cnt_q = số word đã có của block hiện tại (0..16).
//
// DoubleBuf = 1: word được dịch vào bộ đệm ghép asm_q (16 word) trong padder. Lõi chép
//   block sang cửa sổ w lúc nhận, nên padder ghép block k+1 trong lúc lõi nén block k
//   (asm_q + w của lõi = double buffer) → 65 cycle/block.
// DoubleBuf = 0: không có asm_q; word được đẩy thẳng vào cửa sổ w của lõi qua ld_en_o/ld_word_o
//   (lõi LoadWords = 1), chỉ khi lõi không nén (ld_ready_i) → ~81 cycle/block, bớt 512 FF.
//
// D18: không có tầng thanh ghi blk_* riêng (trùng với w và chain_q của lõi).
// D22 (2026-12-14): đổi tên theo guide (lowRISC), FSM tách 2 process; hành vi giữ nguyên.
// =============================================================================
module sha256_padder
  import sha256_pkg::*;
#(
    parameter bit DoubleBuf = 1'b1
) (
    input logic clk_i,
    input logic rst_ni,

    // AXI4-Stream vào
    input logic msg_tvalid_i,
    output logic msg_tready_o,
    input logic [31:0] msg_tdata_i,
    input logic [3:0] msg_tkeep_i,
    input logic msg_tlast_i,
    input init_e msg_init_i,  // lấy mẫu ở beat đầu message
    input logic msg_nopad_i,  // 1 = RAW (64 byte, không padding), lấy ở beat đầu
    input logic [255:0] msg_state_i,
    input  logic [7:0]   msg_len_off_i,  // số byte đã được nén trước (0 hoặc 64), lấy ở beat đầu

    // Block ra (tới sha256_core). blk_data_o chỉ có nghĩa khi DoubleBuf = 1.
    output logic          blk_valid_o,
    input  logic          blk_ready_i,
    output logic  [511:0] blk_data_o,
    output init_e         blk_init_o,
    output logic  [255:0] blk_state_o,
    output logic          blk_last_o,   // block cuối của message (chứa độ dài)

    // Nạp word thẳng vào lõi (chỉ dùng khi DoubleBuf = 0)
    input  logic        ld_ready_i,  // lõi đang không nén, được phép dịch word vào w
    output logic        ld_en_o,
    output logic [31:0] ld_word_o,

    output logic proto_err_o
);

  typedef enum logic [2:0] {
    StData,
    StPad80,
    StPadZero,
    StLenHi,
    StLenLo
  } pad_state_e;

  pad_state_e state_d, state_q;
  logic [4:0] cnt_d, cnt_q;  // số word đã có trong block hiện tại (0..16)
  logic blk_first_d, blk_first_q;  // block hiện tại là block đầu của message
  logic blk_last_d, blk_last_q;  // block hiện tại chứa độ dài (block cuối)
  logic first_beat_d, first_beat_q;  // beat kế tiếp là beat đầu của message mới
  logic [60:0] nbytes_d, nbytes_q;  // số byte của message (tính cả len_off)
  init_e init_d, init_q;
  logic nopad_d, nopad_q;  // message hiện tại là RAW
  logic [255:0]
      ld_state_d, ld_state_q;  // trạng thái LOAD; 1 bản là đủ vì lõi chốt nó
                               // vào chain lúc nhận block đầu
  logic proto_err_d, proto_err_q;

  logic blk_full, take;
  assign blk_full    = (cnt_q == 5'd16);
  assign blk_valid_o = blk_full;
  assign take        = blk_full && blk_ready_i;  // lõi nhận block

  // if/else thay cho ?: vì Icarus đòi ép kiểu khi ?: trả về enum
  always_comb begin
    if (blk_first_q) blk_init_o = init_q;
    else blk_init_o = InitCont;
  end
  assign blk_state_o = ld_state_q;
  assign blk_last_o  = blk_last_q;
  assign proto_err_o = proto_err_q;

  // Có thể ghi word ở cycle này: block chưa đủ và (DoubleBuf=0) lõi không nén
  logic can_write;
  assign can_write    = !blk_full && (DoubleBuf || ld_ready_i);
  assign msg_tready_o = (state_q == StData) && can_write;

  logic beat;
  assign beat = msg_tvalid_i && msg_tready_o;

  // Số byte hợp lệ của beat cuối và word đã chèn byte 0x80
  logic [ 2:0] nb;
  logic [31:0] last_word;
  logic        keep_bad;
  always_comb begin
    keep_bad = 1'b0;
    unique case (msg_tkeep_i)
      4'b0000: nb = 3'd0;
      4'b1000: nb = 3'd1;
      4'b1100: nb = 3'd2;
      4'b1110: nb = 3'd3;
      4'b1111: nb = 3'd4;
      default: begin
        nb       = 3'd4;
        keep_bad = 1'b1;
      end
    endcase
    unique case (nb)
      3'd0:    last_word = 32'h8000_0000;
      3'd1:    last_word = {msg_tdata_i[31:24], 24'h80_0000};
      3'd2:    last_word = {msg_tdata_i[31:16], 16'h8000};
      3'd3:    last_word = {msg_tdata_i[31:8], 8'h80};
      default: last_word = msg_tdata_i;  // đủ 4 byte: 0x80 nằm ở word sau
    endcase
  end

  // RAW của message hiện tại (beat đầu thì lấy từ cổng, các beat sau lấy từ thanh ghi)
  logic raw_now;
  assign raw_now = first_beat_q ? msg_nopad_i : nopad_q;

  logic [60:0] nbytes_base;  // số byte trước beat này (beat đầu thì bắt đầu từ len_off)
  assign nbytes_base = first_beat_q ? 61'(msg_len_off_i) : nbytes_q;

  logic [63:0] len_bits;
  assign len_bits = {nbytes_q, 3'b000};

  // ---------------------------------------------------------------------------
  // Word kế tiếp của dòng (tổ hợp)
  // ---------------------------------------------------------------------------
  logic        wr;
  logic [31:0] wr_word;
  always_comb begin
    wr      = 1'b0;
    wr_word = 32'h0;
    unique case (state_q)
      StData: begin
        wr      = beat;
        wr_word = (msg_tlast_i && !raw_now) ? last_word : msg_tdata_i;
      end
      StPad80: begin
        wr      = can_write;
        wr_word = 32'h8000_0000;
      end
      StPadZero: begin
        wr      = can_write;
        wr_word = 32'h0;
      end
      // FIPS 180-4 §5.1.1: 64 bit độ dài (bit), big-endian, ở W14, W15
      StLenHi: begin
        wr      = can_write;
        wr_word = len_bits[63:32];
      end
      StLenLo: begin
        wr      = can_write;
        wr_word = len_bits[31:0];
      end
      default: ;
    endcase
  end

  assign ld_en_o   = !DoubleBuf && wr;
  assign ld_word_o = wr_word;

  // ---------------------------------------------------------------------------
  // Bộ đệm ghép (DoubleBuf = 1): dịch từ phía thấp → word đầu tiên nằm ở [511:480] (W0)
  // ---------------------------------------------------------------------------
  if (DoubleBuf) begin : g_asm
    logic [15:0][31:0] asm_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
      if (!rst_ni) asm_q <= '0;
      else if (wr) asm_q <= {asm_q[14:0], wr_word};
    end
    assign blk_data_o = asm_q;
  end else begin : g_no_asm
    assign blk_data_o = '0;
  end

  // ---------------------------------------------------------------------------
  // Trạng thái kế tiếp
  // ---------------------------------------------------------------------------
  always_comb begin
    state_d      = state_q;
    cnt_d        = cnt_q;
    blk_first_d  = blk_first_q;
    blk_last_d   = blk_last_q;
    first_beat_d = first_beat_q;
    nbytes_d     = nbytes_q;
    init_d       = init_q;
    nopad_d      = nopad_q;
    ld_state_d   = ld_state_q;
    proto_err_d  = 1'b0;

    // Lõi đã nhận block (blk_full ⇒ không có word nào được ghi cùng cycle)
    if (take) begin
      cnt_d       = '0;
      blk_first_d = blk_last_q;  // sau block cuối thì message mới bắt đầu
      blk_last_d  = 1'b0;
    end

    if (wr) cnt_d = cnt_q + 5'd1;

    unique case (state_q)
      StData: begin
        if (beat) begin
          if (first_beat_q) begin
            init_d     = msg_init_i;
            nopad_d    = msg_nopad_i;
            ld_state_d = msg_state_i;
          end
          if (raw_now) begin
            // RAW: đúng 16 word, tlast chỉ để kiểm; word thứ 16 đóng block cuối (nbytes không dùng)
            first_beat_d = (cnt_q == 5'd15);
            proto_err_d  = (msg_tkeep_i != 4'b1111) || (msg_tlast_i != (cnt_q == 5'd15));
            if (cnt_q == 5'd15) blk_last_d = 1'b1;
          end else begin
            first_beat_d = msg_tlast_i;
            proto_err_d  = keep_bad || (!msg_tlast_i && msg_tkeep_i != 4'b1111);
            if (!msg_tlast_i) begin
              nbytes_d = nbytes_base + 61'd4;
            end else begin
              nbytes_d = nbytes_base + 61'(nb);
              if (nb == 3'd4) state_d = StPad80;  // đủ 4 byte → 0x80 ở word sau
              else if (cnt_q == 5'd13)
                state_d = StLenHi;  // 0x80 nằm ở W13 → độ dài ngay sau
              else state_d = StPadZero;
            end
          end
        end
      end

      StPad80: begin
        if (can_write) begin
          if (cnt_q == 5'd13) state_d = StLenHi;
          else state_d = StPadZero;
        end
      end

      // Điền 0 cho tới khi còn đúng 2 word (W14, W15) cho độ dài; nếu 0x80 rơi vào
      // W14/W15 thì điền 0 hết block này rồi sang block mới (cnt về 0 khi lõi nhận).
      StPadZero: begin
        if (can_write && cnt_q == 5'd13) state_d = StLenHi;
      end

      StLenHi: begin
        if (can_write) state_d = StLenLo;
      end

      StLenLo: begin
        if (can_write) begin
          blk_last_d = 1'b1;
          state_d    = StData;
        end
      end

      default: state_d = StData;
    endcase
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q      <= StData;
      cnt_q        <= '0;
      blk_first_q  <= 1'b1;
      blk_last_q   <= 1'b0;
      first_beat_q <= 1'b1;
      nbytes_q     <= '0;
      init_q       <= InitIv;
      nopad_q      <= 1'b0;
      ld_state_q   <= '0;
      proto_err_q  <= 1'b0;
    end else begin
      state_q      <= state_d;
      cnt_q        <= cnt_d;
      blk_first_q  <= blk_first_d;
      blk_last_q   <= blk_last_d;
      first_beat_q <= first_beat_d;
      nbytes_q     <= nbytes_d;
      init_q       <= init_d;
      nopad_q      <= nopad_d;
      ld_state_q   <= ld_state_d;
      proto_err_q  <= proto_err_d;
    end
  end

endmodule
