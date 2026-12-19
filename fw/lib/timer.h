/* timer.h — đếm chu kỳ bằng mcycle của Ibex, trễ, và nạp lại watchdog.
 * Tác giả: Phạm Chí Đạt. */
#ifndef FW_TIMER_H
#define FW_TIMER_H

#include <stdint.h>

#include "mmio.h"
#include "soc_map.h"
#include "timer_regs.h"

/* Giá trị ghi vào WDT_PET để nạp lại (BLK-TIMER-001, mô tả thanh ghi WDT_PET). */
#define TIMER_WDT_PET_MAGIC 0x50455421u

#define CYCLES_PER_US (SYS_CLK_HZ / 1000000u)
#define CYCLES_PER_MS (SYS_CLK_HZ / 1000u)

#ifdef FW_HOST
uint32_t host_cycles(void);
static inline uint32_t fw_cycles(void) { return host_cycles(); }
#else
/* 32 bit thấp của mcycle; mọi phép so sánh dùng hiệu không dấu nên không lo tràn. */
static inline uint32_t fw_cycles(void) {
  uint32_t v;
  __asm__ volatile("csrr %0, mcycle" : "=r"(v));
  return v;
}
#endif

/* Số chu kỳ đã trôi qua kể từ mốc `start`. */
static inline uint32_t cycles_since(uint32_t start) { return fw_cycles() - start; }

/* Nạp lại watchdog nếu đang bật (REQ-BOOT-007); không bao giờ bật nó. */
static inline void wdt_pet_if_active(void) {
  if (rd32(TIMER_BASE + TIMER_WDT_CTRL_OFFSET) & TIMER_WDT_CTRL_ACTIVE_MASK) {
    wr32(TIMER_BASE + TIMER_WDT_PET_OFFSET, TIMER_WDT_PET_MAGIC);
  }
}

/* Trễ bận (busy-wait) theo chu kỳ; nạp lại watchdog trong lúc chờ. */
void delay_cycles(uint32_t cycles);
static inline void delay_us(uint32_t us) { delay_cycles(us * CYCLES_PER_US); }
static inline void delay_ms(uint32_t ms) { delay_cycles(ms * CYCLES_PER_MS); }

#endif /* FW_TIMER_H */
