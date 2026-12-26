// File: sha256_ref_pkg.sv
// Tác giả: Phạm Chí Đạt
// Mô hình tham chiếu SHA-256/HMAC (FIPS 180-4, FIPS 198-1), độc lập với RTL: K và H(0) tính từ căn bậc ba/hai của số nguyên tố.
package sha256_ref_pkg;
  typedef byte unsigned bytes_t[$];
  bit [31:0] k_tab[64];
  bit [255:0] iv;
  bit ready;

  function automatic bit [31:0] frac32(real x);
    real f = x - $floor(x);
    real hi = $floor(f * 65536.0);
    return {16'($rtoi(hi)), 16'($rtoi($floor((f * 65536.0 - hi) * 65536.0)))};
  endfunction

  function automatic void init();
    int unsigned p = 2, n = 0;
    bit prime;
    if (ready) return;
    while (n < 64) begin
      prime = 1;
      for (int unsigned d = 2; d * d <= p; d++) if (p % d == 0) prime = 0;
      if (prime) begin
        k_tab[n] = frac32(cbrt(real'(p)));
        if (n < 8) iv[255-32*n-:32] = frac32($sqrt(real'(p)));
        n++;
      end
      p++;
    end
    ready = 1;
  endfunction

  function automatic real cbrt(real a);
    real x = a / 3.0 + 1.0;
    repeat (60) x = x - (x * x * x - a) / (3.0 * x * x);
    return x;
  endfunction

  function automatic bit [31:0] ror(bit [31:0] x, int unsigned n);
    return (x >> n) | (x << (32 - n));
  endfunction

  function automatic bit [255:0] compress(bit [255:0] st, bit [511:0] blk);
    bit [31:0] w[64], v[8], t1, t2;
    init();
    for (int t = 0; t < 64; t++)
    if (t < 16) w[t] = blk[511-32*t-:32];
    else
      w[t] = (ror(
          w[t-2], 17
      ) ^ ror(
          w[t-2], 19
      ) ^ (w[t-2] >> 10)) + w[t-7] + (ror(
          w[t-15], 7
      ) ^ ror(
          w[t-15], 18
      ) ^ (w[t-15] >> 3)) + w[t-16];
    for (int i = 0; i < 8; i++) v[i] = st[255-32*i-:32];
    for (int t = 0; t < 64; t++) begin
      t1 = v[7] + (ror(v[4], 6) ^ ror(v[4], 11) ^ ror(v[4], 25)) +
          ((v[4] & v[5]) ^ (~v[4] & v[6])) + k_tab[t] + w[t];
      t2 = (ror(v[0], 2) ^ ror(v[0], 13) ^ ror(v[0], 22)) +
          ((v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]));
      v[7] = v[6];
      v[6] = v[5];
      v[5] = v[4];
      v[4] = v[3] + t1;
      v[3] = v[2];
      v[2] = v[1];
      v[1] = v[0];
      v[0] = t1 + t2;
    end
    for (int i = 0; i < 8; i++) compress[255-32*i-:32] = st[255-32*i-:32] + v[i];
  endfunction

  // Băm msg từ trạng thái st, off byte đã nén trước (HMAC: 64)
  function automatic bit [255:0] hash_from(bit [255:0] st, bytes_t msg, int unsigned off);
    bytes_t m = msg;
    bit [63:0] nbits = 64'(msg.size() + off) * 8;
    bit [511:0] blk;
    init();
    m.push_back(8'h80);
    while (m.size() % 64 != 56) m.push_back(8'h00);
    for (int i = 7; i >= 0; i--) m.push_back(nbits[8*i+:8]);
    for (int b = 0; b < m.size(); b += 64) begin
      for (int i = 0; i < 64; i++) blk[511-8*i-:8] = m[b+i];
      st = compress(st, blk);
    end
    return st;
  endfunction

  function automatic bit [255:0] sha256(bytes_t msg);
    init();
    return hash_from(iv, msg, 0);
  endfunction

  // Trạng thái sau khi nén K ⊕ pad (key ngắn hơn hoặc bằng 64 byte)
  function automatic bit [255:0] pad_state(bytes_t key, byte unsigned pad);
    bit [511:0] blk;
    init();
    for (int i = 0; i < 64; i++) blk[511-8*i-:8] = (i < key.size() ? key[i] : 8'h00) ^ pad;
    return compress(iv, blk);
  endfunction

  function automatic bytes_t to_bytes(bit [255:0] d);
    for (int i = 0; i < 32; i++) to_bytes.push_back(d[255-8*i-:8]);
  endfunction

  function automatic bit [255:0] hmac(bytes_t key, bytes_t msg);
    bytes_t k = key;
    if (key.size() > 64) k = to_bytes(sha256(key));
    return hash_from(pad_state(k, 8'h5C), to_bytes(hash_from(pad_state(k, 8'h36), msg, 64)), 64);
  endfunction

  function automatic bytes_t str_bytes(string s);
    for (int i = 0; i < s.len(); i++) str_bytes.push_back(s[i]);
  endfunction
endpackage
