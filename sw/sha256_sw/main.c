// main.c — Kiểm chứng + benchmark SHA-256 phần mềm trên Ibex (Simple System, Verilator)
//
// 1) Kiểm 81 vector NIST CAVP (ShortMsg 65 + LongMsg 16), mỗi vector băm 2 cách:
//    một lần sha256(), và update từng 7 byte (thử đường làm đầy block dở).
// 2) Benchmark bằng mcycle (đếm cycle thật của Ibex):
//    - Hàm nén ổn định: (T(256 block) - T(16 block)) / 240 → cycle/block, giống cách đo lõi HW.
//    - sha256() trọn gói (init + update + padding + final) cho nhiều độ dài.
//    Dữ liệu benchmark sinh bằng LCG cố định; digest được in ra để đối chiếu với hashlib.
#include <stdint.h>
#include "simple_system_common.h"
#include "sha256.h"
#include "vectors.h"

#define BENCH_BYTES (256 * 64)
static uint8_t bench_buf[BENCH_BYTES];

static inline uint64_t cycles(void) {
  uint32_t hi, lo, hi2;
  do {
    __asm__ volatile("csrr %0, mcycleh" : "=r"(hi));
    __asm__ volatile("csrr %0, mcycle"  : "=r"(lo));
    __asm__ volatile("csrr %0, mcycleh" : "=r"(hi2));
  } while (hi != hi2);
  return ((uint64_t)hi << 32) | lo;
}

static void putdec(uint32_t v) {
  char s[11]; int n = 0;
  do { s[n++] = '0' + v % 10; v /= 10; } while (v);
  while (n) putchar(s[--n]);
}

static void putkv(const char *k, uint32_t v) { puts(k); putdec(v); putchar('\n'); }

static void putdigest(const uint8_t d[32]) {
  static const char hx[] = "0123456789abcdef";
  for (int i = 0; i < 32; i++) { putchar(hx[d[i] >> 4]); putchar(hx[d[i] & 15]); }
}

static int eq32(const uint8_t *a, const uint8_t *b) {
  for (int i = 0; i < 32; i++) if (a[i] != b[i]) return 0;
  return 1;
}

int main(void) {
  pcount_enable(1);

  // ---------------------------------------------------------------- 1) NIST
  int pass = 0;
  for (int i = 0; i < N_VECS; i++) {
    uint8_t d1[32], d2[32];
    sha256(VECS[i].msg, VECS[i].len, d1);
    sha256_ctx c; sha256_init(&c);
    for (uint32_t o = 0; o < VECS[i].len; o += 7)
      sha256_update(&c, VECS[i].msg + o, VECS[i].len - o < 7 ? VECS[i].len - o : 7);
    sha256_final(&c, d2);
    if (eq32(d1, VECS[i].md) && eq32(d2, VECS[i].md)) pass++;
    else { puts("FAIL vector "); putdec(i); putchar('\n'); }
  }
  puts("NIST_PASS "); putdec(pass); putchar('/'); putdec(N_VECS); putchar('\n');

  // ---------------------------------------------------------------- 2) benchmark
  uint32_t x = 12345;
  for (int i = 0; i < BENCH_BYTES; i++) { x = x * 1103515245u + 12345u; bench_buf[i] = x >> 24; }

  uint32_t h[8];
  uint64_t t0, t16, t256;
  t0 = cycles(); sha256_compress(h, bench_buf, 16);  t16  = cycles() - t0;
  t0 = cycles(); sha256_compress(h, bench_buf, 256); t256 = cycles() - t0;
  putkv("COMPRESS_16BLK_CYC ", (uint32_t)t16);
  putkv("COMPRESS_256BLK_CYC ", (uint32_t)t256);
  putkv("COMPRESS_CYC_PER_BLK_x100 ", (uint32_t)((t256 - t16) * 100 / 240));

  static const uint32_t sizes[] = {0, 55, 64, 1024, BENCH_BYTES};
  for (unsigned k = 0; k < sizeof sizes / sizeof sizes[0]; k++) {
    uint8_t d[32];
    t0 = cycles(); sha256(bench_buf, sizes[k], d); uint64_t t = cycles() - t0;
    puts("HASH len="); putdec(sizes[k]); puts(" cyc="); putdec((uint32_t)t);
    puts(" digest="); putdigest(d); putchar('\n');
  }
  puts("DONE\n");
  return 0;
}
