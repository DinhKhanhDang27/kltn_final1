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
// Kiến trúc: bộ đệm ghép (asm, 16 word) + thanh ghi block xuất (blk) → double buffer:
// trong lúc lõi nén block k (65 cycle), padder ghép block k+1 (≥17 cycle) → lõi không phải chờ.
// =============================================================================
module sha256_padder
  import sha256_pkg::*;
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

  // Block ra (tới sha256_core)
  output logic         blk_valid,
  input  logic         blk_ready,
  output logic [511:0] blk_data,
  output init_e        blk_init,
  output logic [255:0] blk_state,
  output logic         blk_last,    // block cuối của message (chứa độ dài)

  output logic         proto_err
);

  typedef enum logic [1:0] {S_DATA, S_PAD80, S_PADZ} state_e;
  state_e st;

  logic [15:0][31:0] asm_q;          // asm_q[15] = W0 (bit cao nhất của block), word i ở asm_q[15-i]
  logic [4:0]        cnt_q;          // số word đã ghép (0..16)
  logic              asm_first_q;    // block đang ghép là block đầu của message
  logic              asm_last_q;     // block đang ghép chứa độ dài (block cuối)
  logic              first_beat_q;   // beat kế tiếp là beat đầu của message mới
  logic [60:0]       nbytes_q;       // số byte của message (tính cả s_len_off)
  init_e             init_q;
  logic [255:0]      state_q;

  // ---------------------------------------------------------------------------
  // Chuyển bộ đệm ghép sang thanh ghi block xuất
  // ---------------------------------------------------------------------------
  logic asm_full, blk_free, move;
  assign asm_full = (cnt_q == 5'd16);
  assign blk_free = !blk_valid || blk_ready;
  assign move     = asm_full && blk_free;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      blk_valid <= 1'b0;
      blk_data  <= '0;
      blk_init  <= INIT_IV;
      blk_state <= '0;
      blk_last  <= 1'b0;
    end else if (move) begin
      blk_valid <= 1'b1;
      blk_data  <= asm_q;
      if (asm_first_q) blk_init <= init_q;
      else             blk_init <= INIT_CONT;
      blk_state <= state_q;
      blk_last  <= asm_last_q;
    end else if (blk_ready) begin
      blk_valid <= 1'b0;
    end
  end

  // ---------------------------------------------------------------------------
  // Ghép word và sinh padding
  // ---------------------------------------------------------------------------
  // Vị trí ghi của word kế tiếp trong asm_q (word i ở asm_q[15-i]). Tách thành tín hiệu
  // 4 bit riêng để độ rộng chỉ số không phụ thuộc ngữ cảnh biểu thức: nếu viết ~cnt_q[3:0]
  // ngay trong chỉ số, sv2v dịch thành (~cnt_q[3:0])*32 và phép đảo bị mở rộng lên 32 bit.
  logic [3:0] wpos;
  assign wpos = 4'd15 - cnt_q[3:0];

  logic can_write;                   // còn chỗ trong bộ đệm ghép ở cycle này
  assign can_write = !asm_full;
  assign s_tready  = (st == S_DATA) && can_write;

  logic beat;
  assign beat = s_tvalid && s_tready;

  // Số byte hợp lệ của beat cuối và từ đã chèn byte 0x80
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

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st           <= S_DATA;
      asm_q        <= '0;
      cnt_q        <= '0;
      asm_first_q  <= 1'b1;
      asm_last_q   <= 1'b0;
      first_beat_q <= 1'b1;
      nbytes_q     <= '0;
      init_q       <= INIT_IV;
      state_q      <= '0;
      proto_err    <= 1'b0;
    end else begin
      proto_err <= 1'b0;

      // Bộ đệm ghép được giải phóng: block kế tiếp của cùng message không còn là block đầu
      if (move) begin
        cnt_q       <= '0;
        asm_first_q <= asm_last_q;   // sau block cuối thì message mới bắt đầu
        asm_last_q  <= 1'b0;
      end

      unique case (st)
        S_DATA: if (beat) begin
          if (first_beat_q) begin
            init_q  <= s_init;
            state_q <= s_state;
          end
          first_beat_q <= s_tlast;
          proto_err    <= keep_bad || (!s_tlast && s_tkeep != 4'b1111);
          if (!s_tlast) begin
            asm_q[wpos] <= s_tdata;
            nbytes_q          <= nbytes_base + 61'd4;
          end else begin
            asm_q[wpos] <= last_word;
            nbytes_q          <= nbytes_base + 61'(nb);
            if (nb == 3'd4) st <= S_PAD80;   // đủ 4 byte → 0x80 ở word sau
            else            st <= S_PADZ;
          end
          cnt_q <= cnt_q + 5'd1;
        end

        S_PAD80: if (can_write) begin
          asm_q[wpos] <= 32'h8000_0000;
          cnt_q             <= cnt_q + 5'd1;
          st                <= S_PADZ;
        end

        S_PADZ: if (can_write) begin
          if (cnt_q == 5'd14) begin
            // FIPS 180-4 §5.1.1: 64 bit độ dài (bit), big-endian, ở 2 word cuối
            asm_q[1]   <= len_bits[63:32];   // W14
            asm_q[0]   <= len_bits[31:0];    // W15
            cnt_q      <= 5'd16;
            asm_last_q <= 1'b1;
            st         <= S_DATA;
          end else begin
            asm_q[wpos] <= 32'h0;
            cnt_q             <= cnt_q + 5'd1;
          end
        end

        default: st <= S_DATA;
      endcase
    end
  end

endmodule
