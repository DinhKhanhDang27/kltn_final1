/* hash — băm một file do PC gửi qua JTAG theo bốn đường trên cùng dữ liệu và đo cycle từng đường:
 * phần mềm C (sw/sha256_sw), phần mềm assembly (sha256_compress.S), bộ tăng tốc do CPU nạp, bộ tăng tốc qua DMA.
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Giao thức qua biến toàn cục `hashbox` (sw/pc_app/jtag_tool.py, lệnh hash; địa chỉ lấy từ ELF):
 *   PC ghi data[], len, last rồi tăng seq (ghi sau cùng). Ứng dụng băm khối đó rồi đặt ack = seq.
 *   Khối không phải cuối phải dài đúng chunk_bytes (bội của 64). Sau khối cuối, digest và cycle hợp lệ trước
 *   khi ack đổi.
 * Đường CPU nạp: một message kiểu FILE kéo dài qua nhiều khối, chỉ khối cuối đặt LAST.
 * Đường DMA: một lần START là một message trọn vẹn (D94), nên chỉ đo khi cả file nằm trong một khối;
 * dma_done = 0 nghĩa là không đo.
 * Hai đường phần mềm dùng chung phần đệm cuối message, chỉ khác hàm nén. Cycle không tính lúc chờ PC.
 */
#include <stdint.h>

#include "dma_regs.h"
#include "mmio.h"
#include "sha256.h"
#include "sha256_cluster_regs.h"
#include "soc_map.h"
#include "timer.h"
#include "uart.h"

#define HASHBOX_MAGIC 0x48534148u /* "HASH" */
#define CHUNK_BYTES   10240u
#define CL(off)       (CLUSTER_BASE + (off))
#define DMA(off)      (DMA_BASE + (off))
#define TIMEOUT       (SYS_CLK_HZ / 20u) /* 50 ms */

typedef struct {
  volatile uint32_t magic, chunk_bytes, seq, ack, len, last;
  volatile uint32_t err, hw_cycles, c_cycles, asm_cycles, dma_cycles, dma_done;
  volatile uint32_t hw_digest[8], dma_digest[8], c_digest[8], asm_digest[8]; /* word 0 = H0 */
  volatile uint32_t data[CHUNK_BYTES / 4u];
} hashbox_t;

hashbox_t hashbox;

typedef void (*compress_fn)(uint32_t h[8], const uint8_t *blk, size_t nblk);
void sha256_compress_asm(uint32_t h[8], const uint8_t *blk, size_t nblk);

typedef struct {
  uint32_t h[8];
  uint32_t total; /* byte */
} sw_state_t;

static void sw_init(sw_state_t *s) {
  static const uint32_t iv[8] = {0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au,
                                 0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u}; /* FIPS 180-4 §5.3.3 */
  for (uint32_t i = 0; i < 8; i++) {
    s->h[i] = iv[i];
  }
  s->total = 0;
}

/* Băm một khối; khối không phải cuối dài bội của 64. Khối cuối được đệm theo FIPS 180-4 §5.1.1. */
static void sw_chunk(sw_state_t *s, compress_fn f, const uint8_t *p, uint32_t len, int last) {
  static uint8_t tail[128];
  uint32_t whole = len / 64u;
  s->total += len;
  f(s->h, p, whole);
  if (!last) {
    return;
  }
  uint32_t rem = len - 64u * whole;
  uint32_t n = rem < 56u ? 64u : 128u;
  for (uint32_t i = 0; i < n; i++) {
    tail[i] = i < rem ? p[64u * whole + i] : 0u;
  }
  tail[rem] = 0x80u;
  uint64_t bits = (uint64_t)s->total * 8u;
  for (uint32_t i = 0; i < 8; i++) {
    tail[n - 1u - i] = (uint8_t)(bits >> (8u * i));
  }
  f(s->h, tail, n / 64u);
}

static void hw_start(void) {
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK | SHA256_CLUSTER_CTRL_SRC_SEL_MASK);
  wr32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET), 0xFu);
  wr32(CL(SHA256_CLUSTER_CPU_MSG_ID_OFFSET), 1u);
}

static void hw_feed(uint32_t len, int first, int last) {
  uint32_t nwords = (len + 3u) / 4u;
  if (nwords == 0 && last) {
    nwords = 1; /* file rỗng: một word với last_keep = 0 */
  }
  for (uint32_t w = 0; w < nwords; w++) {
    uint32_t keep = len - 4u * w >= 4u ? 4u : len - 4u * w;
    uint32_t word = keep ? __builtin_bswap32(hashbox.data[w]) : 0u; /* byte đầu ở bit 31:24 */
    if (keep < 4u && keep != 0u) {
      word &= 0xFFFFFFFFu << (8u * (4u - keep));
    }
    uint32_t ctrl = keep << SHA256_CLUSTER_CPU_MSG_CTRL_LAST_KEEP_SHIFT;
    if (first && w == 0) {
      ctrl |= SHA256_CLUSTER_CPU_MSG_CTRL_SOF_MASK;
    }
    if (last && w == nwords - 1u) {
      ctrl |= SHA256_CLUSTER_CPU_MSG_CTRL_LAST_MASK;
    }
    while ((rd32(CL(SHA256_CLUSTER_CPU_FIFO_LVL_OFFSET)) & SHA256_CLUSTER_CPU_FIFO_LVL_FREE_MASK) == 0) {
    }
    wr32(CL(SHA256_CLUSTER_CPU_MSG_CTRL_OFFSET), ctrl);
    wr32(CL(SHA256_CLUSTER_CPU_DATA_OFFSET), word);
  }
}

/* Lấy kết quả vào dig; trả 1 nếu quá hạn hoặc phần tử báo lỗi. */
static uint32_t hw_result(volatile uint32_t *dig) {
  uint32_t t0 = fw_cycles();
  while (rd32(CL(SHA256_CLUSTER_STATUS_OFFSET)) & SHA256_CLUSTER_STATUS_RES_EMPTY_MASK) {
    if (fw_cycles() - t0 > TIMEOUT) {
      return 1;
    }
  }
  uint32_t meta = rd32(CL(SHA256_CLUSTER_RES_META_OFFSET)); /* đọc META lấy phần tử ra khỏi FIFO */
  for (uint32_t i = 0; i < 8; i++) {
    dig[i] = rd32(CL(SHA256_CLUSTER_RES_DIGEST0_OFFSET) + 4u * i);
  }
  return !(meta & SHA256_CLUSTER_RES_META_VALID_MASK) || (meta & SHA256_CLUSTER_RES_META_ERR_MASK) != 0;
}

/* Cả file trong data[]: DMA đẩy vào cụm qua AXI4-Stream (nguồn AXIS, src_sel = 0). len > 0. */
static uint32_t dma_hash(uint32_t len) {
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_SOFT_RST_MASK);
  wr32(CL(SHA256_CLUSTER_CTRL_OFFSET), SHA256_CLUSTER_CTRL_EN_MASK);
  wr32(CL(SHA256_CLUSTER_ERR_FLAGS_OFFSET), 0xFu);
  wr32(DMA(DMA_INTR_STATE_OFFSET), DMA_INTR_STATE_DONE_MASK);
  wr32(DMA(DMA_SRC_ADDR_OFFSET), (uint32_t)(uintptr_t)hashbox.data);
  wr32(DMA(DMA_LEN_OFFSET), len);
  wr32(DMA(DMA_TUSER_LO_OFFSET), 0u); /* FILE, không HMAC, frame_id = stream_id = 0 */
  wr32(DMA(DMA_TUSER_HI_OFFSET), 0u);
  wr32(DMA(DMA_CTRL_OFFSET), DMA_CTRL_START_MASK);
  uint32_t err = hw_result(hashbox.dma_digest);
  err |= (rd32(DMA(DMA_STATUS_OFFSET)) & DMA_STATUS_ERR_MASK) != 0;
  err |= rd32(DMA(DMA_BYTES_DONE_OFFSET)) != len;
  return err;
}

int main(void) {
  static sw_state_t c_st, asm_st;
  int first = 1;

  uart_init();
  hashbox.chunk_bytes = CHUNK_BYTES;
  hashbox.seq = 0;
  hashbox.ack = 0;
  hashbox.magic = HASHBOX_MAGIC; /* ghi sau cùng: PC chờ giá trị này */
  uart_puts("hash ready\r\n");

  for (;;) {
    uint32_t seq = hashbox.seq;
    if (seq == hashbox.ack) {
      continue;
    }
    uint32_t len = hashbox.len;
    int last = hashbox.last != 0;
    const uint8_t *p = (const uint8_t *)hashbox.data;
    if (first) {
      hashbox.err = 0;
      hashbox.hw_cycles = 0;
      hashbox.c_cycles = 0;
      hashbox.asm_cycles = 0;
      hashbox.dma_cycles = 0;
      hashbox.dma_done = 0;
      hw_start();
      sw_init(&c_st);
      sw_init(&asm_st);
    }

    uint32_t t0 = fw_cycles();
    hw_feed(len, first, last);
    if (last) {
      hashbox.err |= hw_result(hashbox.hw_digest);
    }
    hashbox.hw_cycles += fw_cycles() - t0;

    if (first && last && len > 0) {
      t0 = fw_cycles();
      hashbox.err |= dma_hash(len) << 1;
      hashbox.dma_cycles = fw_cycles() - t0;
      hashbox.dma_done = 1;
    }

    t0 = fw_cycles();
    sw_chunk(&c_st, sha256_compress, p, len, last);
    hashbox.c_cycles += fw_cycles() - t0;
    t0 = fw_cycles();
    sw_chunk(&asm_st, sha256_compress_asm, p, len, last);
    hashbox.asm_cycles += fw_cycles() - t0;

    if (last) {
      for (uint32_t i = 0; i < 8; i++) {
        hashbox.c_digest[i] = c_st.h[i];
        hashbox.asm_digest[i] = asm_st.h[i];
      }
    }
    first = last;
    hashbox.ack = seq;
  }
}
