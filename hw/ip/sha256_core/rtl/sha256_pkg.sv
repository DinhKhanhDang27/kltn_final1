// =============================================================================
// sha256_pkg.sv — Hằng số và hàm logic của SHA-256
//
// Tham chiếu: NIST FIPS 180-4 (docs/references/standards/NIST.FIPS.180-4.pdf)
//   §4.1.2  Hàm logic Ch, Maj, Σ0, Σ1, σ0, σ1
//   §4.2.2  Hằng số K[0..63]
//   §5.3.3  Giá trị khởi tạo H(0)
// =============================================================================
package sha256_pkg;

  // §5.3.3 — H(0), H0 ở bit cao nhất (big-endian như digest chuẩn)
  localparam logic [255:0] SHA256_IV = {
    32'h6a09e667,
    32'hbb67ae85,
    32'h3c6ef372,
    32'ha54ff53a,
    32'h510e527f,
    32'h9b05688c,
    32'h1f83d9ab,
    32'h5be0cd19
  };

  // §4.2.2 — K[t], t = 0..63
  function automatic logic [31:0] k_const(input logic [5:0] t);
    case (t)
      6'd0: k_const = 32'h428a2f98;
      6'd1: k_const = 32'h71374491;
      6'd2: k_const = 32'hb5c0fbcf;
      6'd3: k_const = 32'he9b5dba5;
      6'd4: k_const = 32'h3956c25b;
      6'd5: k_const = 32'h59f111f1;
      6'd6: k_const = 32'h923f82a4;
      6'd7: k_const = 32'hab1c5ed5;
      6'd8: k_const = 32'hd807aa98;
      6'd9: k_const = 32'h12835b01;
      6'd10: k_const = 32'h243185be;
      6'd11: k_const = 32'h550c7dc3;
      6'd12: k_const = 32'h72be5d74;
      6'd13: k_const = 32'h80deb1fe;
      6'd14: k_const = 32'h9bdc06a7;
      6'd15: k_const = 32'hc19bf174;
      6'd16: k_const = 32'he49b69c1;
      6'd17: k_const = 32'hefbe4786;
      6'd18: k_const = 32'h0fc19dc6;
      6'd19: k_const = 32'h240ca1cc;
      6'd20: k_const = 32'h2de92c6f;
      6'd21: k_const = 32'h4a7484aa;
      6'd22: k_const = 32'h5cb0a9dc;
      6'd23: k_const = 32'h76f988da;
      6'd24: k_const = 32'h983e5152;
      6'd25: k_const = 32'ha831c66d;
      6'd26: k_const = 32'hb00327c8;
      6'd27: k_const = 32'hbf597fc7;
      6'd28: k_const = 32'hc6e00bf3;
      6'd29: k_const = 32'hd5a79147;
      6'd30: k_const = 32'h06ca6351;
      6'd31: k_const = 32'h14292967;
      6'd32: k_const = 32'h27b70a85;
      6'd33: k_const = 32'h2e1b2138;
      6'd34: k_const = 32'h4d2c6dfc;
      6'd35: k_const = 32'h53380d13;
      6'd36: k_const = 32'h650a7354;
      6'd37: k_const = 32'h766a0abb;
      6'd38: k_const = 32'h81c2c92e;
      6'd39: k_const = 32'h92722c85;
      6'd40: k_const = 32'ha2bfe8a1;
      6'd41: k_const = 32'ha81a664b;
      6'd42: k_const = 32'hc24b8b70;
      6'd43: k_const = 32'hc76c51a3;
      6'd44: k_const = 32'hd192e819;
      6'd45: k_const = 32'hd6990624;
      6'd46: k_const = 32'hf40e3585;
      6'd47: k_const = 32'h106aa070;
      6'd48: k_const = 32'h19a4c116;
      6'd49: k_const = 32'h1e376c08;
      6'd50: k_const = 32'h2748774c;
      6'd51: k_const = 32'h34b0bcb5;
      6'd52: k_const = 32'h391c0cb3;
      6'd53: k_const = 32'h4ed8aa4a;
      6'd54: k_const = 32'h5b9cca4f;
      6'd55: k_const = 32'h682e6ff3;
      6'd56: k_const = 32'h748f82ee;
      6'd57: k_const = 32'h78a5636f;
      6'd58: k_const = 32'h84c87814;
      6'd59: k_const = 32'h8cc70208;
      6'd60: k_const = 32'h90befffa;
      6'd61: k_const = 32'ha4506ceb;
      6'd62: k_const = 32'hbef9a3f7;
      default: k_const = 32'hc67178f2;
    endcase
  endfunction

  function automatic logic [31:0] rotr(input logic [31:0] x, input int unsigned n);
    rotr = (x >> n) | (x << (32 - n));
  endfunction

  // §4.1.2 — (4.2)..(4.7)
  function automatic logic [31:0] ch(input logic [31:0] x, input logic [31:0] y,
                                     input logic [31:0] z);
    ch = (x & y) ^ (~x & z);
  endfunction

  function automatic logic [31:0] maj(input logic [31:0] x, input logic [31:0] y,
                                      input logic [31:0] z);
    maj = (x & y) ^ (x & z) ^ (y & z);
  endfunction

  function automatic logic [31:0] bsig0(input logic [31:0] x);
    bsig0 = rotr(x, 2) ^ rotr(x, 13) ^ rotr(x, 22);
  endfunction

  function automatic logic [31:0] bsig1(input logic [31:0] x);
    bsig1 = rotr(x, 6) ^ rotr(x, 11) ^ rotr(x, 25);
  endfunction

  function automatic logic [31:0] ssig0(input logic [31:0] x);
    ssig0 = rotr(x, 7) ^ rotr(x, 18) ^ (x >> 3);
  endfunction

  function automatic logic [31:0] ssig1(input logic [31:0] x);
    ssig1 = rotr(x, 17) ^ rotr(x, 19) ^ (x >> 10);
  endfunction

  // Chế độ khởi tạo trạng thái khi nạp một block (giá trị mã hóa giữ nguyên: 0/1/2)
  typedef enum logic [1:0] {
    InitCont = 2'd0,  // tiếp tục từ chaining value hiện tại (block thứ 2 trở đi của message)
    InitIv = 2'd1,  // bắt đầu message mới từ H(0)
    InitLoad = 2'd2   // bắt đầu từ trạng thái nạp ngoài (HMAC: trạng thái ipad/opad tính sẵn)
  } init_e;

endpackage
