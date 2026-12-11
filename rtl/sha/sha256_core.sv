// =============================================================================
// sha256_core.sv — Lõi nén SHA-256, 1 round/cycle, 65 cycle/block
//
// Tham chiếu: NIST FIPS 180-4 §6.2.2 (SHA-256 hash computation)
//
// Lõi chỉ thực hiện HÀM NÉN trên từng block 512 bit đã được padding.
// Padding (§5.1.1) do khối sha256_padder phía trước đảm nhiệm.
//
// Lịch thời gian (back-to-back):
//   cycle 0      : nhận block (in_valid & in_ready) → nạp a..h và cửa sổ W
//   cycle 1..64  : round t = 0..63
//   cycle 65     : S_FINAL — H ← H + (a..h); đồng thời nhận được block kế tiếp
//                  → thông lượng 65 cycle/block = 512/65 ≈ 7,88 bit/cycle
//   out_valid    : xung 1 cycle sau S_FINAL; digest giữ nguyên tới lần S_FINAL sau
//                  (kể cả khi message mới đã bắt đầu)
//
// Message schedule (§6.2.2 bước 1) dùng cửa sổ trượt 16 word: mỗi cycle
// W[t] = w[0], sinh W[t+16] = σ1(w[14]) + w[9] + σ0(w[1]) + w[0] và dịch cửa sổ.
// → chỉ cần 16 thanh ghi 32 bit thay vì 64.
// =============================================================================
module sha256_core
  import sha256_pkg::*;
(
  input  logic         clk,
  input  logic         rst_n,

  // Block vào: word W0 ở bit [511:480] (big-endian, đúng thứ tự byte của message)
  input  logic         in_valid,
  output logic         in_ready,
  input  logic [511:0] in_block,
  input  init_e        in_init,
  input  logic [255:0] in_state,   // dùng khi in_init == INIT_LOAD

  // Kết quả: H0 ở bit [255:224]
  output logic         out_valid,  // xung 1 cycle khi xong một block
  output logic [255:0] digest,     // trạng thái H hiện tại (= digest nếu là block cuối)
  output logic         busy
);

  typedef enum logic [1:0] {S_IDLE, S_ROUND, S_FINAL} state_e;
  state_e st;

  logic [5:0]        t;            // chỉ số round
  logic [31:0]       a, b, c, d, e, f, g, h;
  logic [15:0][31:0] w;            // w[0] = W[t]
  logic [255:0]      chain_q;            // chaining value của message đang băm
  logic [255:0]      dig_q;        // digest đầu ra, tách riêng để block đầu của message
                                   // kế tiếp (nhận ngay ở S_FINAL) không ghi đè kết quả

  // ---------------------------------------------------------------------------
  // Datapath một round (§6.2.2 bước 3)
  // ---------------------------------------------------------------------------
  logic [31:0] t1, t2, w_next;
  always_comb begin
    t1     = h + bsig1(e) + ch(e, f, g) + k_const(t) + w[0];
    t2     = bsig0(a) + maj(a, b, c);
    w_next = ssig1(w[14]) + w[9] + ssig0(w[1]) + w[0];
  end

  // §6.2.2 bước 4: giá trị trung gian H(i) = H(i-1) + (a..h)
  logic [255:0] h_sum;
  assign h_sum = { chain_q[255:224] + a, chain_q[223:192] + b, chain_q[191:160] + c, chain_q[159:128] + d,
                   chain_q[127:96]  + e, chain_q[95:64]   + f, chain_q[63:32]   + g, chain_q[31:0]    + h };

  // Trạng thái khởi tạo cho block mới; ở S_FINAL "tiếp tục" lấy h_sum (chưa kịp ghi vào H)
  logic [255:0] init_state;
  always_comb begin
    unique case (in_init)
      INIT_IV:   init_state = SHA256_IV;
      INIT_LOAD: init_state = in_state;
      default:   init_state = (st == S_FINAL) ? h_sum : chain_q;
    endcase
  end

  assign in_ready = (st != S_ROUND);
  assign busy     = (st != S_IDLE);
  assign digest   = dig_q;

  logic accept;
  assign accept = in_valid & in_ready;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st        <= S_IDLE;
      t         <= '0;
      out_valid <= 1'b0;
      chain_q         <= '0;
      dig_q     <= '0;
      {a, b, c, d, e, f, g, h} <= '0;
      w         <= '0;
    end else begin
      out_valid <= (st == S_FINAL);

      if (st == S_FINAL) begin
        chain_q     <= h_sum;
        dig_q <= h_sum;
      end

      if (accept) begin
        // Block mới: nếu không phải CONT thì H cũng lấy theo trạng thái khởi tạo
        if (in_init != INIT_CONT) chain_q <= init_state;
        {a, b, c, d, e, f, g, h} <= init_state;
        w  <= {in_block[31:0],    in_block[63:32],   in_block[95:64],   in_block[127:96],
               in_block[159:128], in_block[191:160], in_block[223:192], in_block[255:224],
               in_block[287:256], in_block[319:288], in_block[351:320], in_block[383:352],
               in_block[415:384], in_block[447:416], in_block[479:448], in_block[511:480]};
        t  <= '0;
        st <= S_ROUND;
      end else begin
        unique case (st)
          S_ROUND: begin
            h <= g;  g <= f;  f <= e;  e <= d + t1;
            d <= c;  c <= b;  b <= a;  a <= t1 + t2;
            w <= {w_next, w[15:1]};
            t <= t + 6'd1;
            if (t == 6'd63) st <= S_FINAL;
          end
          S_FINAL: st <= S_IDLE;
          default: ;
        endcase
      end
    end
  end

endmodule
