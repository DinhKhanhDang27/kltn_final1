// =============================================================================
// sha256_core.sv — Lõi nén SHA-256, 1 round/cycle, 65 cycle/block
//
// Tham chiếu: NIST FIPS 180-4 §6.2.2 (SHA-256 hash computation)
//
// Lõi chỉ thực hiện HÀM NÉN trên từng block 512 bit đã được padding.
// Padding (§5.1.1) do khối sha256_padder phía trước đảm nhiệm.
//
// Lịch thời gian (back-to-back):
//   cycle 0       : nhận block (blk_valid_i & blk_ready_o) → nạp a..h và cửa sổ W
//   cycle 1..64   : round t = 0..63
//   cycle 65      : StFinal — H ← H + (a..h); đồng thời nhận được block kế tiếp
//                   → thông lượng 65 cycle/block = 512/65 ≈ 7,88 bit/cycle
//   digest_valid_o: bật trong đúng cycle StFinal, digest_o (= H + a..h, tổ hợp) chỉ hợp lệ
//                   trong cycle đó → bên dùng phải chốt lại (engine chốt vào res_digest_o).
//
// Message schedule (§6.2.2 bước 1) dùng cửa sổ trượt 16 word: mỗi cycle
// W[t] = w[0], sinh W[t+16] = σ1(w[14]) + w[9] + σ0(w[1]) + w[0] và dịch cửa sổ.
// → chỉ cần 16 thanh ghi 32 bit thay vì 64.
//
// LoadWords = 1 (dùng cho engine DoubleBuf = 0): cửa sổ w kiêm luôn bộ đệm ghép.
//   Ngoài StRound, mỗi xung ld_en_i dịch một word vào w[15] (word đầu tiên trôi xuống w[0]
//   sau 16 lần). Khi nhận block, lõi bắt đầu nén trên w hiện có, blk_data_i bị bỏ qua.
//
// 2026-12-14 (D22): đổi tên theo guide (lowRISC), FSM tách 2 process; hành vi giữ nguyên.
// =============================================================================
module sha256_core
  import sha256_pkg::*;
#(
    parameter bit LoadWords = 1'b0
) (
    input logic clk_i,
    input logic rst_ni,

    // Block vào: word W0 ở bit [511:480] (big-endian, đúng thứ tự byte của message)
    input  logic          blk_valid_i,
    output logic          blk_ready_o,
    input  logic  [511:0] blk_data_i,
    input  init_e         blk_init_i,
    input  logic  [255:0] blk_state_i,  // dùng khi blk_init_i == InitLoad

    // Nạp từng word vào w (chỉ khi LoadWords = 1; chỉ được bật khi blk_ready_o = 1)
    input logic        ld_en_i,
    input logic [31:0] ld_word_i,

    // Kết quả: H0 ở bit [255:224]
    output logic digest_valid_o,  // bật trong cycle StFinal
    output logic [255:0] digest_o,        // H(i) của block vừa xong, chỉ hợp lệ khi digest_valid_o
    output logic busy_o
);

  typedef enum logic [1:0] {
    StIdle,
    StRound,
    StFinal
  } state_e;

  state_e state_d, state_q;
  logic [5:0] round_d, round_q;  // chỉ số round t
  logic [7:0][31:0] wv_d, wv_q;  // biến làm việc: wv[7] = a, ..., wv[0] = h
  logic [15:0][31:0] w_d, w_q;  // cửa sổ message schedule, w[0] = W[t]
  logic [7:0][31:0] chain_d, chain_q;  // chaining value H của message đang băm, [7] = H0

  // ---------------------------------------------------------------------------
  // Datapath một round (§6.2.2 bước 3)
  // ---------------------------------------------------------------------------
  logic [31:0] a, b, c, d, e, f, g, h;
  assign {a, b, c, d, e, f, g, h} = wv_q;

  logic [31:0] t1, t2, w_next;
  assign t1     = h + bsig1(e) + ch(e, f, g) + k_const(round_q) + w_q[0];
  assign t2     = bsig0(a) + maj(a, b, c);
  assign w_next = ssig1(w_q[14]) + w_q[9] + ssig0(w_q[1]) + w_q[0];

  // §6.2.2 bước 4: giá trị trung gian H(i) = H(i-1) + (a..h)
  logic [7:0][31:0] h_sum;
  always_comb begin
    for (int i = 0; i < 8; i++) begin
      h_sum[i] = chain_q[i] + wv_q[i];
    end
  end

  // Trạng thái khởi tạo cho block mới; ở StFinal "tiếp tục" lấy h_sum (chưa kịp ghi vào H)
  logic [255:0] init_state;
  always_comb begin
    unique case (blk_init_i)
      InitIv:   init_state = SHA256_IV;
      InitLoad: init_state = blk_state_i;
      default:  init_state = (state_q == StFinal) ? h_sum : chain_q;
    endcase
  end

  // Block vào → cửa sổ w: W0 (bit cao nhất) nằm ở w[0]
  logic [15:0][31:0] blk_words;
  always_comb begin
    for (int i = 0; i < 16; i++) begin
      blk_words[i] = blk_data_i[511-32*i-:32];
    end
  end

  logic accept;
  assign accept         = blk_valid_i & blk_ready_o;
  assign blk_ready_o    = (state_q != StRound);
  assign busy_o         = (state_q != StIdle);
  assign digest_valid_o = (state_q == StFinal);
  assign digest_o       = h_sum;

  // ---------------------------------------------------------------------------
  // Trạng thái kế tiếp
  // ---------------------------------------------------------------------------
  always_comb begin
    state_d = state_q;
    round_d = round_q;
    wv_d    = wv_q;
    w_d     = w_q;
    chain_d = chain_q;

    if (state_q == StFinal) chain_d = h_sum;

    if (accept) begin
      // Block mới: nếu không phải tiếp tục thì H cũng lấy theo trạng thái khởi tạo
      if (blk_init_i != InitCont) chain_d = init_state;
      wv_d    = init_state;
      round_d = '0;
      state_d = StRound;
      if (!LoadWords) w_d = blk_words;
    end else begin
      unique case (state_q)
        StRound: begin
          // §6.2.2 bước 3: h=g, g=f, f=e, e=d+T1, d=c, c=b, b=a, a=T1+T2 (thứ tự a..h)
          wv_d    = {t1 + t2, a, b, c, d + t1, e, f, g};
          w_d     = {w_next, w_q[15:1]};
          round_d = round_q + 6'd1;
          if (round_q == 6'd63) state_d = StFinal;
        end
        StFinal: state_d = StIdle;
        default: ;
      endcase
      // Nạp word (chỉ ngoài StRound; ở StFinal w không còn được dùng)
      if (LoadWords && ld_en_i && state_q != StRound) w_d = {ld_word_i, w_q[15:1]};
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q <= StIdle;
      round_q <= '0;
      wv_q    <= '0;
      w_q     <= '0;
      chain_q <= '0;
    end else begin
      state_q <= state_d;
      round_q <= round_d;
      wv_q    <= wv_d;
      w_q     <= w_d;
      chain_q <= chain_d;
    end
  end

endmodule
