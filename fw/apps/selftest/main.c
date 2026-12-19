/* selftest — ứng dụng thử phần cứng SoC qua UART: SYSCTRL.ID, SRAM, TIMER, cluster SHA-256 (đường CPU).
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Có thể chạy từ SRAM (nạp bằng bootloader, link_sram.ld) hoặc nhúng trong ROM (link_app_rom.ld).
 * Cuối cùng in "SELFTEST PASS" hoặc "SELFTEST FAIL" rồi dừng. Mỗi mục in một dòng "ten: ok|FAIL ...".
 * Vector băm: NIST FIPS 180-4 / NIST CSRC "SHA-256 example" ("abc" và chuỗi 56 byte hai block);
 * đã đối chiếu với hashlib.sha256. Địa chỉ thanh ghi lấy từ *_regs.h do reggen sinh.
 */
#include <stdint.h>

#include "crc32.h"
#include "dma_regs.h"
#include "gpio_regs.h"
#include "intmap_regs.h"
#include "mmio.h"
#include "sha256_cluster_regs.h"
#include "soc_map.h"
#include "sysctrl_regs.h"
#include "timer.h"
#include "timer_regs.h"
#include "uart.h"

#define SYSCTRL_ID_VALUE 0x53595343u /* "SYSC" (rtl/sysctrl/sysctrl_regs.yml) */
#define CLUSTER_ID_VALUE 0x53484132u /* "SHA2" (rtl/sha256_cluster/sha256_cluster_regs.yml) */

#define SYS(off) (SYSCTRL_BASE + (off))
#define TMR(off) (TIMER_BASE + (off))
#define CL(off)  (CLUSTER_BASE + (off))
#define DMA(off) (DMA_BASE + (off))
#define GPO(off) (GPIO_BASE + (off))
#define IMP(off) (INTMAP_BASE + (off))

/* Chỉ số nguồn của intmap (docs/system/soc_spec.md, "Nguồn ngắt intmap"): 2 TIMER, 6 DMA. Ngắt nhanh n của Ibex là mie[16 + n]. */
#define INTMAP_SRC_TIMER 2u
#define INTMAP_SRC_DMA   6u
#define MIE_MSIE (1u << 3)
#define MIE_MTIE (1u << 7)
#define MIE_FAST(n) (1u << (16u + (n)))
#define MCAUSE_IRQ(n) (0x80000000u | (n))

static uint32_t g_fail;

/* Vùng thử SRAM do trình liên kết cấp (không đè lên mã, dữ liệu hay ngăn xếp). */
static volatile uint32_t scratch[1024] __attribute__((section(".noinit")));

static void report(const char *name, int ok) {
  uart_puts(name);
  uart_puts(ok ? ": ok\r\n" : ": FAIL\r\n");
  if (!ok) {
    g_fail++;
  }
}

static void print_kv(const char *k, uint32_t v) {
  uart_puts("  ");
  uart_puts(k);
  uart_puts("=0x");
  uart_put_hex(v, 8);
  uart_puts("\r\n");
}

/* ---- 1. SYSCTRL -------------------------------------------------------------------------------------------- */

static void test_sysctrl(void) {
  uint32_t id = rd32(SYS(SYSCTRL_ID_OFFSET));
  print_kv("id", id);
  print_kv("version", rd32(SYS(SYSCTRL_VERSION_OFFSET)));
  print_kv("target", rd32(SYS(SYSCTRL_TARGET_OFFSET)));
  print_kv("boot_mode", rd32(SYS(SYSCTRL_BOOT_MODE_OFFSET)));
  report("sysctrl_id", id == SYSCTRL_ID_VALUE);
}

/* ---- 2. SRAM: word, byte, nửa word, địa chỉ-trong-địa chỉ ------------------------------------------------- */

static void test_sram(void) {
  const uint32_t n = sizeof(scratch) / sizeof(scratch[0]);
  int ok = 1;
  static const uint32_t pat[] = {0x00000000u, 0xFFFFFFFFu, 0xAAAAAAAAu, 0x55555555u};
  for (uint32_t p = 0; p < 4; p++) {
    for (uint32_t i = 0; i < n; i++) {
      scratch[i] = pat[p];
    }
    for (uint32_t i = 0; i < n; i++) {
      ok &= (scratch[i] == pat[p]);
    }
  }
  for (uint32_t i = 0; i < n; i++) {
    scratch[i] = (uint32_t)(uintptr_t)&scratch[i] ^ (i * 0x9E3779B1u);
  }
  for (uint32_t i = 0; i < n; i++) {
    ok &= (scratch[i] == ((uint32_t)(uintptr_t)&scratch[i] ^ (i * 0x9E3779B1u)));
  }
  /* một bit chạy qua từng vị trí của một word */
  for (uint32_t b = 0; b < 32; b++) {
    scratch[0] = 1u << b;
    ok &= (scratch[0] == (1u << b));
  }
  /* truy cập byte và nửa word (byte lane) */
  volatile uint8_t *b8 = (volatile uint8_t *)scratch;
  volatile uint16_t *h16 = (volatile uint16_t *)scratch;
  scratch[1] = 0;
  b8[4] = 0x11;
  b8[5] = 0x22;
  b8[6] = 0x33;
  b8[7] = 0x44;
  ok &= (scratch[1] == 0x44332211u);
  h16[2] = 0xBEEFu;
  ok &= (scratch[1] == 0x4433BEEFu);
  h16[3] = 0xCAFEu;
  ok &= (scratch[1] == 0xCAFEBEEFu);
  ok &= (b8[7] == 0xCA && b8[4] == 0xEF);
  report("sram", ok);
}

/* ---- 3. TIMER: một tick 1 us, one-shot 1000 tick = 1 ms đo bằng mcycle ----------------------------------- */

static void test_timer(void) {
  int ok = 1;
  wr32(TMR(TIMER_PRESCALE_OFFSET), CYCLES_PER_US - 1u);
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0); /* dừng, xóa COUNT và done */
  wr32(TMR(TIMER_TIMER0_CMP_OFFSET), 1000u);
  uint32_t t0 = fw_cycles();
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), TIMER_TIMER0_CTRL_EN_MASK); /* một lần */
  uint32_t guard = 0;
  while (!(rd32(TMR(TIMER_TIMER0_CTRL_OFFSET)) & TIMER_TIMER0_CTRL_DONE_MASK) && cycles_since(t0) < 20u * CYCLES_PER_MS) {
    guard++;
  }
  uint32_t dt = cycles_since(t0);
  uint32_t done = (rd32(TMR(TIMER_TIMER0_CTRL_OFFSET)) & TIMER_TIMER0_CTRL_DONE_MASK) != 0;
  uint32_t count = rd32(TMR(TIMER_TIMER0_COUNT_OFFSET));
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
  wr32(TMR(TIMER_PRESCALE_OFFSET), 0);
  uart_puts("  1ms: cycles=");
  uart_put_dec(dt);
  uart_puts(" expect~");
  uart_put_dec(CYCLES_PER_MS);
  uart_puts(" count=");
  uart_put_dec(count);
  uart_puts("\r\n");
  (void)guard;
  /* thời gian đo trong ±10 % của 1 ms (cộng độ trễ thăm dò vài chục chu kỳ) */
  ok &= done;
  ok &= (dt >= CYCLES_PER_MS - CYCLES_PER_MS / 10u) && (dt <= CYCLES_PER_MS + CYCLES_PER_MS / 10u);
  ok &= (count >= 1000u);
  report("timer", ok);
}

/* ---- 4. Cluster SHA-256, đường CPU -------------------------------------------------------------------------- */

/* Chờ kết quả trong FIFO kết quả của cluster rồi so với digest mong đợi (và frame_id, stream_id nếu check_ids). Trả 0 nếu đúng. */
static int sha_result(uint32_t len, const uint32_t expect[8], int check_ids, uint32_t frame_id, uint32_t stream_id) {
  uint32_t t0 = fw_cycles();
  while (rd32(CL(SHA256_CLUSTER_STATUS_OFFSET)) & SHA256_CLUSTER_STATUS_RES_EMPTY_MASK) {
    if (cycles_since(t0) > 50u * CYCLES_PER_MS) {
      uart_puts("  sha: timeout\r\n");
      return 1;
    }
  }
  uint32_t meta = rd32(CL(SHA256_CLUSTER_RES_META_OFFSET)); /* đọc META lấy phần tử ra khỏi FIFO */
  uint32_t rlen = rd32(CL(SHA256_CLUSTER_RES_LEN_OFFSET));
  int bad = 0;
  bad |= !(meta & SHA256_CLUSTER_RES_META_VALID_MASK);
  bad |= (meta & SHA256_CLUSTER_RES_META_ERR_MASK) != 0;
  bad |= (meta & SHA256_CLUSTER_RES_META_HMAC_MASK) != 0;
  bad |= (rlen != len);
  if (check_ids) {
    uint32_t fid = rd32(CL(SHA256_CLUSTER_RES_FRAME_ID_OFFSET));
    bad |= (fid != frame_id);
    bad |= ((meta & SHA256_CLUSTER_RES_META_STREAM_ID_MASK) != stream_id);
    bad |= ((meta & SHA256_CLUSTER_RES_META_MODE_MASK) != 0);
  }
  uint32_t dig[8];
  for (uint32_t i = 0; i < 8; i++) {
    dig[i] = rd32(CL(SHA256_CLUSTER_RES_DIGEST0_OFFSET) + 4u * i);
    bad |= (dig[i] != expect[i]);
  }
  if (bad) {
    print_kv("meta", meta);
    print_kv("len", rlen);
    print_kv("err_flags", rd32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET)));
    for (uint32_t i = 0; i < 8; i++) {
      print_kv("digest", dig[i]);
    }
  }
  return bad;
}

/* Gửi message qua đường CPU (kiểu FILE, không HMAC) và đọc digest. Trả 0 nếu đúng. */
static int sha_cpu(const char *msg, uint32_t len, const uint32_t expect[8]) {
  /* Cấu hình: bật, nguồn CPU, soft_rst trước để sạch FIFO và cờ (soft_rst không xóa CTRL.en/src_sel). */
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK | SHA256_CLUSTER_CTRL_SRC_SEL_MASK);
  wr32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET), 0xFu); /* w1c */
  wr32(CL(SHA256_CLUSTER_CPU_MSG_ID_OFFSET), 0x1234u);

  uint32_t nwords = (len + 3u) / 4u;
  for (uint32_t w = 0; w < nwords; w++) {
    uint32_t word = 0;
    uint32_t keep = 0;
    for (uint32_t b = 0; b < 4; b++) { /* byte đầu ở bit 31:24 (rtl/sha256_cluster/sha256_cluster_regs.yml, CPU_DATA) */
      uint32_t idx = w * 4u + b;
      uint32_t byte = idx < len ? (uint8_t)msg[idx] : 0u;
      word |= byte << (24 - 8 * b);
      keep += idx < len;
    }
    uint32_t ctrl = (0u << SHA256_CLUSTER_CPU_MSG_CTRL_MODE_SHIFT) | (0x5Au << SHA256_CLUSTER_CPU_MSG_CTRL_STREAM_ID_SHIFT);
    ctrl |= keep << SHA256_CLUSTER_CPU_MSG_CTRL_LAST_KEEP_SHIFT;
    if (w == 0) {
      ctrl |= SHA256_CLUSTER_CPU_MSG_CTRL_SOF_MASK;
    }
    if (w == nwords - 1u) {
      ctrl |= SHA256_CLUSTER_CPU_MSG_CTRL_LAST_MASK;
    }
    uint32_t t0 = fw_cycles();
    while ((rd32(CL(SHA256_CLUSTER_CPU_FIFO_LVL_OFFSET)) & SHA256_CLUSTER_CPU_FIFO_LVL_FREE_MASK) == 0) {
      if (cycles_since(t0) > 10u * CYCLES_PER_MS) {
        return 1;
      }
    }
    wr32(CL(SHA256_CLUSTER_CPU_MSG_CTRL_OFFSET), ctrl);
    wr32(CL(SHA256_CLUSTER_CPU_DATA_OFFSET), word);
  }

  return sha_result(len, expect, 0, 0, 0);
}

static void test_cluster(void) {
  uint32_t id = rd32(CL(SHA256_CLUSTER_ID_OFFSET));
  print_kv("cluster_id", id);
  print_kv("cluster_cfg", rd32(CL(SHA256_CLUSTER_CFG_OFFSET)));
  report("cluster_id", id == CLUSTER_ID_VALUE);

  static const uint32_t abc[8] = {0xba7816bfu, 0x8f01cfeau, 0x414140deu, 0x5dae2223u,
                                  0xb00361a3u, 0x96177a9cu, 0xb410ff61u, 0xf20015adu};
  report("sha256_abc", sha_cpu("abc", 3, abc) == 0);
#ifndef SELFTEST_SHORT
  static const uint32_t two_block[8] = {0x248d6a61u, 0xd20638b8u, 0xe5c02693u, 0x0c3e6039u,
                                        0xa33ce459u, 0x64ff2167u, 0xf6ecedd4u, 0x19db06c1u};
  report("sha256_448bit", sha_cpu("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", 56, two_block) == 0);
#endif
}

/* ---- 5. DMA MEM2STREAM -> cluster (đường B), thăm dò và bằng ngắt --------------------------------------------- */

static const uint32_t dig_abc[8] = {0xba7816bfu, 0x8f01cfeau, 0x414140deu, 0x5dae2223u,
                                    0xb00361a3u, 0x96177a9cu, 0xb410ff61u, 0xf20015adu};
/* Message mẫu: byte i = (7 i + 3) mod 256 (python hashlib.sha256, độ dài 301 và 1001). */
static const uint32_t dig_p301[8] = {0xae00e2edu, 0x877b3586u, 0xe9f533cbu, 0xdd3ff852u,
                                     0x8158e276u, 0x599f471du, 0xaeb84481u, 0x0b98ff7au};
static const uint32_t dig_p1001[8] = {0x58bd4632u, 0xb5bd5c2fu, 0x04a2d0a9u, 0xadb26b3du,
                                      0x9b75f09cu, 0x5b360518u, 0x3474ac23u, 0x99aea7f1u};

/* ---- ngắt: trình xử lý ghi lại mcause và trạng thái nguồn ----------------------------------------------------- */

static volatile uint32_t irq_count;      /* số lần vào trình xử lý */
static volatile uint32_t irq_cause;      /* mcause của lần vào đầu tiên */
static volatile uint32_t irq_src_state;  /* trạng thái nguồn đọc được trong trình xử lý (trước khi xóa) */
static volatile uint32_t irq_raw_after;  /* INTMAP.RAW ngay sau khi xóa cờ ở nguồn */

static inline void csr_mie_set(uint32_t m) { __asm__ volatile("csrs mie, %0" ::"r"(m)); }
static inline void csr_mie_clr(uint32_t m) { __asm__ volatile("csrc mie, %0" ::"r"(m)); }
static inline void irq_global(int on) {
  if (on) {
    __asm__ volatile("csrsi mstatus, 8");
  } else {
    __asm__ volatile("csrci mstatus, 8");
  }
}

/* Gọi đầu mỗi trình xử lý. Nếu vào quá 4 lần (cờ không xóa được: bão ngắt) thì tắt hết mie để chương trình còn chạy tiếp. */
static inline void irq_enter(void) {
  uint32_t c;
  __asm__ volatile("csrr %0, mcause" : "=r"(c));
  if (irq_count == 0) {
    irq_cause = c;
  }
  if (++irq_count > 4) {
    __asm__ volatile("csrw mie, zero");
  }
}

static void irq_reset(void) {
  irq_count = 0;
  irq_cause = 0;
  irq_src_state = 0;
  irq_raw_after = 0xFFFFFFFFu;
}

/* Chờ tới khi có ít nhất một ngắt hoặc quá ms mili giây. */
static void irq_wait(uint32_t ms) {
  uint32_t t0 = fw_cycles();
  while (irq_count == 0 && cycles_since(t0) < ms * CYCLES_PER_MS) {
  }
}

/* Sau khi chờ thêm một chút: phải đúng một lần vào trình xử lý với cause mong đợi. */
static int irq_verdict(const char *name, uint32_t cause) {
  delay_us(200); /* nếu cờ không xóa, ngắt thứ hai sẽ tới trong khoảng này */
  irq_global(0);
  csr_mie_clr(MIE_MSIE | MIE_MTIE | MIE_FAST(INTMAP_SRC_TIMER) | MIE_FAST(INTMAP_SRC_DMA));
  int ok = (irq_count == 1) && (irq_cause == cause);
  if (!ok) {
    uart_puts("  ");
    uart_puts(name);
    uart_puts(": count=");
    uart_put_dec(irq_count);
    uart_puts(" mcause=0x");
    uart_put_hex(irq_cause, 8);
    uart_puts(" expect=0x");
    uart_put_hex(cause, 8);
    uart_puts("\r\n");
  }
  return ok;
}

void __attribute__((interrupt)) isr_msoft(void) {
  irq_enter();
  irq_src_state = rd32(IMP(INTMAP_SW_IRQ_OFFSET));
  wr32(IMP(INTMAP_SW_IRQ_OFFSET), 0); /* xóa: ghi 0 vào SW_IRQ.set */
}

void __attribute__((interrupt)) isr_mtimer(void) {
  irq_enter();
  irq_src_state = rd32(TMR(TIMER_TIMER0_COUNT_OFFSET));
  wr32(TMR(TIMER_TIMER1_CMP_OFFSET), 0xFFFFFFFFu); /* CMP64 = tối đa: hạ mức irq_timer */
  wr32(TMR(TIMER_TIMER0_CMP_OFFSET), 0xFFFFFFFFu);
}

void __attribute__((interrupt)) isr_fast2(void) { /* intmap nguồn 2 = TIMER irq_o */
  irq_enter();
  irq_src_state = rd32(IMP(INTMAP_STATUS_OFFSET));
  wr32(TMR(TIMER_INTR_STATE_OFFSET), TIMER_INTR_STATE_TIMER0_MASK); /* w1c */
  irq_raw_after = rd32(IMP(INTMAP_RAW_OFFSET));
  if (irq_raw_after & (1u << INTMAP_SRC_TIMER)) { /* chưa hạ: dừng timer để khỏi bão ngắt */
    wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
    wr32(TMR(TIMER_INTR_STATE_OFFSET), TIMER_INTR_STATE_TIMER0_MASK);
  }
}

void __attribute__((interrupt)) isr_fast6(void) { /* intmap nguồn 6 = DMA irq_o */
  irq_enter();
  irq_src_state = rd32(DMA(DMA_INTR_STATE_OFFSET));
  wr32(DMA(DMA_INTR_STATE_OFFSET), DMA_INTR_STATE_DONE_MASK); /* w1c */
  irq_raw_after = rd32(IMP(INTMAP_RAW_OFFSET));
  if (irq_raw_after & (1u << INTMAP_SRC_DMA)) {
    wr32(DMA(DMA_INTR_ENABLE_OFFSET), 0);
  }
}

/* ---- DMA ------------------------------------------------------------------------------------------------------ */

/* Điền message mẫu vào vùng scratch: 3 byte "abc", còn lại byte i = (7 i + 3) mod 256. */
static void fill_msg(uint32_t len) {
  volatile uint8_t *b = (volatile uint8_t *)scratch;
  for (uint32_t i = 0; i < len; i++) {
    b[i] = (len == 3) ? (uint8_t)("abc"[i]) : (uint8_t)(7u * i + 3u);
  }
}

/* DMA băm một message nằm trong SRAM; use_irq = 1 thì chờ bằng ngắt (intmap nguồn 6 -> ngắt nhanh 6). Trả 0 nếu đúng. */
static int dma_hash(uint32_t len, const uint32_t expect[8], int use_irq) {
  const uint32_t frame_id = 0x0ABCDEF1u & 0x1FFFFFFFu; /* tuser[52:21] */
  const uint32_t stream_id = 0xC0DEu;
  const uint32_t tuser_lo = (frame_id << 21) | (stream_id << 5); /* mode = FILE (0), hmac = 0, keyslot = 0 */
  const uint32_t tuser_hi = frame_id >> 11;
  int bad = 0;

  fill_msg(len);
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK); /* nguồn AXIS (src_sel = 0) */
  wr32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET), 0xFu);
  wr32(DMA(DMA_INTR_STATE_OFFSET), DMA_INTR_STATE_DONE_MASK);
  wr32(DMA(DMA_INTR_ENABLE_OFFSET), use_irq ? DMA_INTR_ENABLE_DONE_MASK : 0);
  wr32(DMA(DMA_SRC_ADDR_OFFSET), (uint32_t)(uintptr_t)scratch);
  wr32(DMA(DMA_LEN_OFFSET), len);
  wr32(DMA(DMA_TUSER_LO_OFFSET), tuser_lo);
  wr32(DMA(DMA_TUSER_HI_OFFSET), tuser_hi);

  irq_reset();
  if (use_irq) {
    wr32(IMP(INTMAP_ENABLE_OFFSET), 1u << INTMAP_SRC_DMA);
    csr_mie_set(MIE_FAST(INTMAP_SRC_DMA));
    irq_global(1);
  }
  wr32(DMA(DMA_CTRL_OFFSET), DMA_CTRL_START_MASK);

  uint32_t t0 = fw_cycles();
  if (use_irq) {
    irq_wait(200);
    bad |= !irq_verdict("dma", MCAUSE_IRQ(16u + INTMAP_SRC_DMA));
  }
  while (!(rd32(DMA(DMA_STATUS_OFFSET)) & DMA_STATUS_DONE_MASK)) {
    if (cycles_since(t0) > 200u * CYCLES_PER_MS) {
      uart_puts("  dma: timeout\r\n");
      return 1;
    }
  }
  uint32_t st = rd32(DMA(DMA_STATUS_OFFSET));
  uint32_t done_bytes = rd32(DMA(DMA_BYTES_DONE_OFFSET));
  uint32_t intr = rd32(DMA(DMA_INTR_STATE_OFFSET));
  bad |= (st & DMA_STATUS_ERR_MASK) != 0;
  bad |= (st & DMA_STATUS_BUSY_MASK) != 0;
  bad |= (done_bytes != len);
  if (use_irq) {
    bad |= !(irq_src_state & DMA_INTR_STATE_DONE_MASK); /* cờ done phải đang đặt khi vào trình xử lý */
    bad |= (irq_raw_after & (1u << INTMAP_SRC_DMA)) != 0;
    bad |= (intr & DMA_INTR_STATE_DONE_MASK) != 0;      /* và đã xóa */
  } else {
    bad |= !(intr & DMA_INTR_STATE_DONE_MASK);
    wr32(DMA(DMA_INTR_STATE_OFFSET), DMA_INTR_STATE_DONE_MASK);
    bad |= (rd32(DMA(DMA_INTR_STATE_OFFSET)) & DMA_INTR_STATE_DONE_MASK) != 0;
  }
  if (bad) {
    print_kv("dma_status", st);
    print_kv("dma_bytes_done", done_bytes);
    print_kv("dma_intr_state", intr);
    print_kv("irq_src_state", irq_src_state);
  }
  bad |= sha_result(len, expect, 1, frame_id, stream_id);
  wr32(IMP(INTMAP_ENABLE_OFFSET), 0);
  wr32(DMA(DMA_INTR_ENABLE_OFFSET), 0);
  return bad;
}

static void test_dma(void) {
  report("dma_abc", dma_hash(3, dig_abc, 0) == 0);
  report("dma_301", dma_hash(301, dig_p301, 0) == 0);
  report("dma_1001", dma_hash(1001, dig_p1001, 0) == 0);
  report("dma_irq", dma_hash(3, dig_abc, 1) == 0);
}

/* ---- 6. Ngắt: phần mềm, timer 64 bit (mtime), nguồn qua intmap -------------------------------------------------- */

static void test_irq(void) {
  int ok;
  /* a) irq_software: INTMAP.SW_IRQ.set -> mie.MSIE, mcause = ngắt 3 */
  irq_reset();
  csr_mie_set(MIE_MSIE);
  irq_global(1);
  wr32(IMP(INTMAP_SW_IRQ_OFFSET), INTMAP_SW_IRQ_SET_MASK);
  irq_wait(10);
  ok = irq_verdict("soft", MCAUSE_IRQ(3)) && (irq_src_state & INTMAP_SW_IRQ_SET_MASK) && !(rd32(IMP(INTMAP_SW_IRQ_OFFSET)) & 1u);
  report("irq_soft", ok);

  /* b) irq_timer: TIMER ở chế độ 64 bit (D91), tick 1 us; CMP64 = COUNT64 + 500 us, hạ bằng cách tăng CMP64 */
  wr32(TMR(TIMER_PRESCALE_OFFSET), CYCLES_PER_US - 1u);
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
  wr32(TMR(TIMER_TIMER1_CMP_OFFSET), 0xFFFFFFFFu); /* nửa cao trước, như mtimecmp */
  wr32(TMR(TIMER_TIMER0_CMP_OFFSET), 0xFFFFFFFFu);
  irq_reset();
  csr_mie_set(MIE_MTIE);
  irq_global(1);
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), TIMER_TIMER0_CTRL_EN_MASK | TIMER_TIMER0_CTRL_MODE64_MASK);
  uint32_t now = rd32(TMR(TIMER_TIMER0_COUNT_OFFSET));
  wr32(TMR(TIMER_TIMER0_CMP_OFFSET), now + 500u);
  wr32(TMR(TIMER_TIMER1_CMP_OFFSET), 0u); /* nửa cao về 0 sau nửa thấp (như mtimecmp): CMP64 = now + 500 us */
  irq_wait(20);
  ok = irq_verdict("timer64", MCAUSE_IRQ(7));
  ok &= (irq_src_state >= now + 500u) && (irq_src_state < now + 500u + 100u); /* COUNT lúc vào: sát CMP */
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
  wr32(TMR(TIMER_PRESCALE_OFFSET), 0);
  report("irq_timer64", ok);

  /* c) ngắt qua intmap: TIMER0 một lần -> irq_o (nguồn 2) -> irq_fast_o[2] -> mie[18], mcause = 0x80000012 */
  wr32(TMR(TIMER_PRESCALE_OFFSET), CYCLES_PER_US - 1u);
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
  wr32(TMR(TIMER_TIMER0_CMP_OFFSET), 300u);
  wr32(TMR(TIMER_INTR_STATE_OFFSET), 0xFu);
  wr32(TMR(TIMER_INTR_ENABLE_OFFSET), TIMER_INTR_ENABLE_TIMER0_MASK);
  irq_reset();
  wr32(IMP(INTMAP_ENABLE_OFFSET), 1u << INTMAP_SRC_TIMER);
  csr_mie_set(MIE_FAST(INTMAP_SRC_TIMER));
  irq_global(1);
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), TIMER_TIMER0_CTRL_EN_MASK);
  irq_wait(20);
  ok = irq_verdict("intmap_timer", MCAUSE_IRQ(16u + INTMAP_SRC_TIMER));
  ok &= (irq_src_state & (1u << INTMAP_SRC_TIMER)) != 0;  /* INTMAP.STATUS thấy nguồn 2 */
  ok &= (irq_raw_after & (1u << INTMAP_SRC_TIMER)) == 0;  /* w1c ở TIMER hạ được RAW */
  ok &= (rd32(IMP(INTMAP_STATUS_OFFSET)) & (1u << INTMAP_SRC_TIMER)) == 0;
  wr32(TMR(TIMER_TIMER0_CTRL_OFFSET), 0);
  wr32(TMR(TIMER_INTR_ENABLE_OFFSET), 0);
  wr32(TMR(TIMER_INTR_STATE_OFFSET), 0xFu);
  wr32(IMP(INTMAP_ENABLE_OFFSET), 0);
  wr32(TMR(TIMER_PRESCALE_OFFSET), 0);
  report("irq_intmap_timer", ok);
}

/* ---- 7. GPIO: ghi gpio_out rồi đọc lại qua DATA_OUT_RB (không có đường vòng sang gpio_in) ------------------------ */

static void test_gpio(void) {
  uint32_t n = rd32(GPO(GPIO_CFG_OFFSET)) & GPIO_CFG_NUM_OUT_MASK;
  uint32_t mask = n >= 32u ? 0xFFFFFFFFu : ((1u << n) - 1u);
  int ok = (n > 0);
  print_kv("gpio_num_out", n);
  wr32(GPO(GPIO_DATA_OUT_OFFSET), 0xA5A5A5A5u);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == (0xA5A5A5A5u & mask));
  wr32(GPO(GPIO_DATA_OUT_OFFSET), 0x5A5A5A5Au);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == (0x5A5A5A5Au & mask));
  wr32(GPO(GPIO_DATA_OUT_OFFSET), 0);
  wr32(GPO(GPIO_OUT_SET_OFFSET), 0x0000F00Fu);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == (0x0000F00Fu & mask));
  wr32(GPO(GPIO_OUT_CLR_OFFSET), 0x00000005u);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == (0x0000F00Au & mask));
  wr32(GPO(GPIO_OUT_TGL_OFFSET), 0x000000FFu);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == (0x0000F0F5u & mask));
  uint32_t last = rd32(GPO(GPIO_DATA_OUT_RB_OFFSET));
  wr32(GPO(GPIO_DATA_OUT_OFFSET), 0);
  ok &= (rd32(GPO(GPIO_DATA_OUT_RB_OFFSET)) == 0);
  if (!ok) {
    print_kv("gpio_last", last);
  }
  report("gpio", ok);
}


int main(void) {
  uart_init();
  uart_puts("\r\nselftest start\r\n");
  test_sysctrl();
  test_sram();
  test_timer();
  test_cluster();
  test_dma();
  test_irq();
  test_gpio();
  uart_puts(g_fail ? "SELFTEST FAIL\r\n" : "SELFTEST PASS\r\n");
  uart_flush();
  for (;;) {
    __asm__ volatile("wfi");
  }
}
