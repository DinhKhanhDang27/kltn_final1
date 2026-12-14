// sha256.c — SHA-256 phần mềm, C thuần, không phụ thuộc thư viện (bare-metal)
//
// Tham chiếu: NIST FIPS 180-4
//   §4.1.2 hàm Ch, Maj, Σ0, Σ1, σ0, σ1     §4.2.2 hằng số K
//   §5.1.1 padding                          §5.3.3 giá trị khởi tạo H(0)
//   §6.2.2 hàm nén (message schedule dùng cửa sổ 16 word, giống lõi phần cứng)
//
// Viết theo kiểu "triển khai C tham chiếu hợp lý": vòng lặp 64 round, không dùng
// bảng tra hay assembly, để compiler tự tối ưu (-O2/-O3/-Os) và tự sinh lệnh `ror`
// khi có Zbb. Đây là đối chứng phần mềm cho bộ tăng tốc (D15).
#include "sha256.h"

#define ROTR(x, n) (((x) >> (n)) | ((x) << (32 - (n))))
#define CH(x, y, z)  (((x) & (y)) ^ (~(x) & (z)))
#define MAJ(x, y, z) (((x) & (y)) ^ ((x) & (z)) ^ ((y) & (z)))
#define BSIG0(x) (ROTR(x, 2) ^ ROTR(x, 13) ^ ROTR(x, 22))
#define BSIG1(x) (ROTR(x, 6) ^ ROTR(x, 11) ^ ROTR(x, 25))
#define SSIG0(x) (ROTR(x, 7) ^ ROTR(x, 18) ^ ((x) >> 3))
#define SSIG1(x) (ROTR(x, 17) ^ ROTR(x, 19) ^ ((x) >> 10))

static const uint32_t K[64] = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
};

static const uint32_t IV[8] = {
  0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
};

static inline uint32_t load_be32(const uint8_t *p) {
  return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static inline void store_be32(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v >> 24); p[1] = (uint8_t)(v >> 16); p[2] = (uint8_t)(v >> 8); p[3] = (uint8_t)v;
}

void sha256_compress(uint32_t h[8], const uint8_t *blk, size_t nblk) {
  uint32_t w[16];
  while (nblk--) {
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int t = 0; t < 64; t++) {
      uint32_t wt;
      if (t < 16) {
        wt = w[t] = load_be32(blk + 4 * t);
      } else {
        // W[t] = σ1(W[t-2]) + W[t-7] + σ0(W[t-15]) + W[t-16], lưu vòng trong 16 word
        wt = w[t & 15] = SSIG1(w[(t - 2) & 15]) + w[(t - 7) & 15] + SSIG0(w[(t - 15) & 15]) + w[t & 15];
      }
      uint32_t t1 = hh + BSIG1(e) + CH(e, f, g) + K[t] + wt;
      uint32_t t2 = BSIG0(a) + MAJ(a, b, c);
      hh = g; g = f; f = e; e = d + t1;
      d = c;  c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
    blk += 64;
  }
}

void sha256_init(sha256_ctx *c) {
  for (int i = 0; i < 8; i++) c->h[i] = IV[i];
  c->buf_len = 0;
  c->total = 0;
}

void sha256_update(sha256_ctx *c, const void *data, size_t len) {
  const uint8_t *p = (const uint8_t *)data;
  c->total += len;
  if (c->buf_len) {                         // làm đầy block dở trước
    while (len && c->buf_len < 64) { c->buf[c->buf_len++] = *p++; len--; }
    if (c->buf_len < 64) return;
    sha256_compress(c->h, c->buf, 1);
    c->buf_len = 0;
  }
  size_t nblk = len / 64;                   // nén thẳng từ bộ đệm người dùng, không chép
  if (nblk) { sha256_compress(c->h, p, nblk); p += 64 * nblk; len -= 64 * nblk; }
  while (len--) c->buf[c->buf_len++] = *p++;
}

void sha256_final(sha256_ctx *c, uint8_t out[32]) {
  uint64_t bits = c->total * 8;
  uint32_t n = c->buf_len;
  c->buf[n++] = 0x80;                       // §5.1.1: bit '1'
  if (n > 56) {                             // không đủ chỗ cho 64 bit độ dài → thêm block
    while (n < 64) c->buf[n++] = 0;
    sha256_compress(c->h, c->buf, 1);
    n = 0;
  }
  while (n < 56) c->buf[n++] = 0;
  store_be32(c->buf + 56, (uint32_t)(bits >> 32));
  store_be32(c->buf + 60, (uint32_t)bits);
  sha256_compress(c->h, c->buf, 1);
  for (int i = 0; i < 8; i++) store_be32(out + 4 * i, c->h[i]);
}

void sha256(const void *data, size_t len, uint8_t out[32]) {
  sha256_ctx c;
  sha256_init(&c);
  sha256_update(&c, data, len);
  sha256_final(&c, out);
}
