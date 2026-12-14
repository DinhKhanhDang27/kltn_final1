// sha256.h — SHA-256 phần mềm (baseline so với bộ tăng tốc, D15)
// Tham chiếu: NIST FIPS 180-4 §4.1.2, §4.2.2, §5.1.1, §5.3.3, §6.2.2
#ifndef SHA256_H
#define SHA256_H
#include <stddef.h>
#include <stdint.h>

typedef struct {
  uint32_t h[8];       // chaining value H(i)
  uint8_t  buf[64];    // phần block chưa đủ
  uint32_t buf_len;    // số byte trong buf
  uint64_t total;      // tổng số byte đã nhận
} sha256_ctx;

void sha256_init(sha256_ctx *c);
void sha256_update(sha256_ctx *c, const void *data, size_t len);
void sha256_final(sha256_ctx *c, uint8_t out[32]);
void sha256(const void *data, size_t len, uint8_t out[32]);

// Hàm nén trên nblk block 64 byte liên tiếp (big-endian), cập nhật h[8].
void sha256_compress(uint32_t h[8], const uint8_t *blk, size_t nblk);

#endif
