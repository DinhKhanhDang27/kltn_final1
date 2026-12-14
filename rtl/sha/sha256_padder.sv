// =============================================================================
// sha256_padder.sv — AXI4-Stream (32 bit, byte) → block 512 bit đã padding
//
// Tham chiếu: NIST FIPS 180-4 §5.1.1 (padding), §5.2.1 (chia block)
//
// Quy ước AXIS (spec §3.4):
//   - Byte đầu tiên của beat nằm ở tdata[31:24] (big-endian, đúng thứ tự mạng).
//     tkeep[3] ứng với tdata[31:24].
//   - Beat không phải cuối: tkeep phải = 4'b1111.
//   - Beat cuối (tlast=1): tkeep dồn trái: 0000 / 1000 / 1100 / 1110 / 1111.
//     Message rỗng = 1 beat có tlast=1, tkeep=0000.
//   - Kênh phụ s_init / s_state / s_len_off được lấy mẫu ở beat ĐẦU của message
//     (giống tuser): INIT_IV cho SHA-256 thường; INIT_LOAD + trạng thái ipad/opad
//     + s_len_off = 64 cho HMAC (độ dài tính cả block K⊕ipad đã nén trước).
//   - Vi phạm quy ước → proto_err (xung 1 cycle), byte vẫn được xử lý như tkeep dồn trái.
//
// Padder sinh một dòng word 32 bit: dữ liệu → 0x80 → 0…0 → độ dài 64 bit (2 word),
// mỗi cycle tối đa một word, đếm cnt_q = số word đã có của block hiện tại (0..16).
//
// DOUBLE_BUF = 1: word được dịch vào bộ đệm ghép asm_q (16 word) trong padder. Lõi chép
//   block sang cửa sổ w lúc nhận, nên padder ghép block k+1 trong lúc lõi nén block k
//   (asm_q + w của lõi = double buffer) → 65 cycle/block.
// DOUBLE_BUF = 0: không có asm_q; word được đẩy thẳng vào cửa sổ w của lõi qua ld_en/ld_word
//   (lõi LOAD_WORDS = 1), chỉ khi lõi không nén (ld_ready) → ~81 cycle/block, bớt 512 FF.
//
// D18 (2026-12-14): bỏ tầng thanh ghi blk_* (512 + 256 + 4 FF) vốn trùng với w và chain_q
// của lõi; asm_q đổi từ ghi theo vị trí sang thanh ghi dịch (bỏ bộ giải mã vị trí ghi).
// =============================================================================
module sha256_padder
  import sha256_pkg::*;
#(
  parameter bit DOUBLE_BUF = 1'b1
)
(
  input  logic         clk,
  input  logic         rst_n,

  // AXI4-Stream vào
  input  logic         s_tvalid,
  output logic         s_tready,
  input  logic [31:0]  s_tdata,
  input  logic [3:0]   s_tkeep,
  input  logic         s_tlast,
  input  init_e        s_init,      // lấy mẫu ở beat đầu message
  input  logic [255:0] s_state,
  input  logic [7:0]   s_len_off,   // số byte đã được nén trước (0 hoặc 64), lấy mẫu ở beat đầu

  // Block ra (tới sha256_core). blk_data chỉ có nghĩa khi DOUBLE_BUF = 1.
  output logic         blk_valid,
  input  logic         blk_ready,
  output logic [511:0] blk_data,
  output init_e        blk_init,
  output logic [255:0] blk_state,
  output logic         blk_last,    // block cuối của message (chứa độ dài)

  // Nạp word thẳng vào lõi (chỉ dùng khi DOUBLE_BUF = 0)
  input  logic         ld_ready,    // lõi đang không nén, được phép dịch word vào w
  output logic         ld_en,
  output logic [31:0]  ld_word,

  output logic         proto_err
);

  typedef enum logic [2:0] {S_DATA, S_PAD80, S_PADZ, S_LENH, S_LENL} state_e;
  state_e st;

  logic [4:0]   cnt_q;          // số word đã có trong block hiện tại (0..16)
  logic         blk_first_q;    // block hiện tại là block đầu của message
  logic         blk_last_q;     // block hiện tại chứa độ dài (block cuối)
  logic         first_beat_q;   // beat kế tiếp là beat đầu của message mới
  logic [60:0]  nbytes_q;       // số byte của message (tính cả s_len_off)
  init_e        init_q;
  logic [255:0] state_q;        // trạng thái LOAD; chỉ cần 1 bản vì lõi chốt nó vào chain_q
                                // lúc nhận block đầu, trước khi message sau bắt đầu ghép

  logic blk_full, take;
  assign blk_full  = (cnt_q == 5'd16);
  assign blk_valid = blk_full;
  assign take      = blk_full && blk_ready;       // lõi nhận block

  always_comb begin
    if (blk_first_q) blk_init = init_q;
    else             blk_init = INIT_CONT;
  end
  assign blk_state = state_q;
  assign blk_last  = blk_last_q;

  // Có thể ghi word ở cycle này: block chưa đủ và (DOUBLE_BUF=0) lõi không nén
  logic can_write;
  assign can_write = !blk_full && (DOUBLE_BUF || ld_ready);
  assign s_tready  = (st == S_DATA) && can_write;

  logic beat;
  assign beat = s_tvalid && s_tready;

  // Số byte hợp lệ của beat cuối và word đã chèn byte 0x80
  logic [2:0]  nb;
  logic [31:0] last_word;
  logic        keep_bad;
  always_comb begin
    keep_bad = 1'b0;
    unique case (s_tkeep)
      4'b0000: nb = 3'd0;
      4'b1000: nb = 3'd1;
      4'b1100: nb = 3'd2;
      4'b1110: nb = 3'd3;
      4'b1111: nb = 3'd4;
      default: begin nb = 3'd4; keep_bad = 1'b1; end
    endcase
    unique case (nb)
      3'd0:    last_word = 32'h8000_0000;
      3'd1:    last_word = {s_tdata[31:24], 24'h80_0000};
      3'd2:    last_word = {s_tdata[31:16], 16'h8000};
      3'd3:    last_word = {s_tdata[31:8],  8'h80};
      default: last_word = s_tdata;          // đủ 4 byte: 0x80 nằm ở word sau
    endcase
  end

  logic [60:0] nbytes_base;          // số byte trước beat này (beat đầu thì bắt đầu từ s_len_off)
  assign nbytes_base = first_beat_q ? 61'(s_len_off) : nbytes_q;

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
    unique case (st)
      S_DATA:  begin wr = beat;      wr_word = s_tlast ? last_word : s_tdata; end
      S_PAD80: begin wr = can_write; wr_word = 32'h8000_0000; end
      S_PADZ:  begin wr = can_write; wr_word = 32'h0;          end
      // FIPS 180-4 §5.1.1: 64 bit độ dài (bit), big-endian, ở W14, W15
      S_LENH:  begin wr = can_write; wr_word = len_bits[63:32]; end
      S_LENL:  begin wr = can_write; wr_word = len_bits[31:0];  end
      default: ;
    endcase
  end

  assign ld_en   = !DOUBLE_BUF && wr;
  assign ld_word = wr_word;

  // ---------------------------------------------------------------------------
  // Bộ đệm ghép (DOUBLE_BUF = 1): dịch từ phía thấp → word đầu tiên nằm ở [511:480] (W0)
  // ---------------------------------------------------------------------------
  if (DOUBLE_BUF) begin : g_asm
    logic [15:0][31:0] asm_q;
    always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n)  asm_q <= '0;
      else if (wr) asm_q <= {asm_q[14:0], wr_word};
    end
    assign blk_data = asm_q;
  end else begin : g_noasm
    assign blk_data = '0;
  end

  // ---------------------------------------------------------------------------
  // Điều khiển
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st           <= S_DATA;
      cnt_q        <= '0;
      blk_first_q  <= 1'b1;
      blk_last_q   <= 1'b0;
      first_beat_q <= 1'b1;
      nbytes_q     <= '0;
      init_q       <= INIT_IV;
      state_q      <= '0;
      proto_err    <= 1'b0;
    end else begin
      proto_err <= 1'b0;

      // Lõi đã nhận block (blk_full ⇒ không có word nào được ghi cùng cycle)
      if (take) begin
        cnt_q       <= '0;
        blk_first_q <= blk_last_q;   // sau block cuối thì message mới bắt đầu
        blk_last_q  <= 1'b0;
      end

      if (wr) cnt_q <= cnt_q + 5'd1;

      unique case (st)
        S_DATA: if (beat) begin
          if (first_beat_q) begin
            init_q  <= s_init;
            state_q <= s_state;
          end
          first_beat_q <= s_tlast;
          proto_err    <= keep_bad || (!s_tlast && s_tkeep != 4'b1111);
          if (!s_tlast) begin
            nbytes_q <= nbytes_base + 61'd4;
          end else begin
            nbytes_q <= nbytes_base + 61'(nb);
            if (nb == 3'd4)          st <= S_PAD80;   // đủ 4 byte → 0x80 ở word sau
            else if (cnt_q == 5'd13) st <= S_LENH;    // word 0x80 là W13 → độ dài ngay sau
            else                     st <= S_PADZ;
          end
        end

        S_PAD80: if (can_write) begin
          if (cnt_q == 5'd13) st <= S_LENH;
          else                st <= S_PADZ;
        end

        // Điền 0 cho tới khi còn đúng 2 word (W14, W15) cho độ dài; nếu 0x80 rơi vào
        // W14/W15 thì điền 0 hết block này rồi sang block mới (cnt về 0 khi lõi nhận).
        S_PADZ: if (can_write && cnt_q == 5'd13) st <= S_LENH;

        S_LENH: if (can_write) st <= S_LENL;

        S_LENL: if (can_write) begin
          blk_last_q <= 1'b1;
          st         <= S_DATA;
        end

        default: st <= S_DATA;
      endcase
    end
  end

endmodule
