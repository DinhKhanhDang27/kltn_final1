/* sha256_compress.S — hàm nén SHA-256 viết tay cho RV32IMC (không dùng Zbb).
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Tham chiếu: NIST FIPS 180-4 §4.1.2 (Ch, Maj, Σ, σ), §4.2.2 (K), §6.2.2 (hàm nén).
 *   void sha256_compress_asm(uint32_t h[8], const uint8_t *blk, size_t nblk);   // ABI ilp32
 *
 * Cách làm: tính trước W[0..63] trên ngăn xếp (256 byte), rồi 64 vòng, trải 8 vòng một lượt để a..h
 * không phải chép qua lại giữa thanh ghi (chỉ đổi vai). a..h = s0..s7.
 * t4 = con trỏ W, t5 = con trỏ K, t6 = cuối W; t0..t2 tạm.
 */

/* rd ^= rotr(rs, n); dùng t2 làm tạm. Hai nửa không chồng bit nên xor được từng nửa. */
.macro XROTR rd, rs, n
  srli t2, \rs, \n
  xor  \rd, \rd, t2
  slli t2, \rs, 32 - \n
  xor  \rd, \rd, t2
.endm

.macro ROUND a, b, c, d, e, f, g, h, i
  lw   t0, 4*\i(t5)          /* K[t] */
  lw   t1, 4*\i(t4)          /* W[t] */
  add  \h, \h, t0
  add  \h, \h, t1
  srli t0, \e, 6             /* Σ1(e) = rotr6 ^ rotr11 ^ rotr25 */
  slli t2, \e, 26
  xor  t0, t0, t2
  XROTR t0, \e, 11
  XROTR t0, \e, 25
  add  \h, \h, t0
  xor  t0, \f, \g            /* Ch(e,f,g) = ((f ^ g) & e) ^ g */
  and  t0, t0, \e
  xor  t0, t0, \g
  add  \h, \h, t0            /* h = T1 */
  add  \d, \d, \h
  srli t0, \a, 2             /* Σ0(a) = rotr2 ^ rotr13 ^ rotr22 */
  slli t2, \a, 30
  xor  t0, t0, t2
  XROTR t0, \a, 13
  XROTR t0, \a, 22
  add  \h, \h, t0
  or   t0, \a, \b            /* Maj(a,b,c) = ((a | b) & c) | (a & b) */
  and  t0, t0, \c
  and  t1, \a, \b
  or   t0, t0, t1
  add  \h, \h, t0            /* h = T1 + T2 */
.endm

  .section .text.sha256_compress_asm, "ax", @progbits
  .align 2
  .globl sha256_compress_asm
  .type  sha256_compress_asm, @function
sha256_compress_asm:
  beqz a2, 9f
  addi sp, sp, -288
  sw   s0, 256(sp)
  sw   s1, 260(sp)
  sw   s2, 264(sp)
  sw   s3, 268(sp)
  sw   s4, 272(sp)
  sw   s5, 276(sp)
  sw   s6, 280(sp)
  sw   s7, 284(sp)

1: /* mỗi block */
  mv   t4, sp
  addi t6, sp, 64
2: /* W[0..15]: đọc big-endian từng byte (blk không cần căn) */
  lbu  t0, 0(a1)
  lbu  t1, 1(a1)
  lbu  t2, 2(a1)
  lbu  t3, 3(a1)
  slli t0, t0, 24
  slli t1, t1, 16
  slli t2, t2, 8
  or   t0, t0, t1
  or   t2, t2, t3
  or   t0, t0, t2
  sw   t0, 0(t4)
  addi a1, a1, 4
  addi t4, t4, 4
  bne  t4, t6, 2b

  addi t6, sp, 256
3: /* W[t] = σ1(W[t-2]) + W[t-7] + σ0(W[t-15]) + W[t-16] */
  lw   t0, -8(t4)
  lw   t1, -60(t4)
  srli t3, t0, 10            /* σ1 = rotr17 ^ rotr19 ^ shr10 */
  XROTR t3, t0, 17
  XROTR t3, t0, 19
  srli t5, t1, 3             /* σ0 = rotr7 ^ rotr18 ^ shr3 */
  XROTR t5, t1, 7
  XROTR t5, t1, 18
  add  t3, t3, t5
  lw   t0, -28(t4)
  lw   t1, -64(t4)
  add  t3, t3, t0
  add  t3, t3, t1
  sw   t3, 0(t4)
  addi t4, t4, 4
  bne  t4, t6, 3b

  lw   s0, 0(a0)
  lw   s1, 4(a0)
  lw   s2, 8(a0)
  lw   s3, 12(a0)
  lw   s4, 16(a0)
  lw   s5, 20(a0)
  lw   s6, 24(a0)
  lw   s7, 28(a0)
  mv   t4, sp
  la   t5, K256
4: /* 8 vòng */
  ROUND s0, s1, s2, s3, s4, s5, s6, s7, 0
  ROUND s7, s0, s1, s2, s3, s4, s5, s6, 1
  ROUND s6, s7, s0, s1, s2, s3, s4, s5, 2
  ROUND s5, s6, s7, s0, s1, s2, s3, s4, 3
  ROUND s4, s5, s6, s7, s0, s1, s2, s3, 4
  ROUND s3, s4, s5, s6, s7, s0, s1, s2, 5
  ROUND s2, s3, s4, s5, s6, s7, s0, s1, 6
  ROUND s1, s2, s3, s4, s5, s6, s7, s0, 7
  addi t4, t4, 32
  addi t5, t5, 32
  bne  t4, t6, 4b

  .macro ADDH reg, off
  lw   t0, \off(a0)
  add  t0, t0, \reg
  sw   t0, \off(a0)
  .endm
  ADDH s0, 0
  ADDH s1, 4
  ADDH s2, 8
  ADDH s3, 12
  ADDH s4, 16
  ADDH s5, 20
  ADDH s6, 24
  ADDH s7, 28
  addi a2, a2, -1
  bnez a2, 1b

  lw   s0, 256(sp)
  lw   s1, 260(sp)
  lw   s2, 264(sp)
  lw   s3, 268(sp)
  lw   s4, 272(sp)
  lw   s5, 276(sp)
  lw   s6, 280(sp)
  lw   s7, 284(sp)
  addi sp, sp, 288
9:
  ret
  .size sha256_compress_asm, . - sha256_compress_asm

  .section .rodata.K256, "a", @progbits
  .align 2
K256:
  .word 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
  .word 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
  .word 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
  .word 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
  .word 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
  .word 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
  .word 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
  .word 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
