/* mmio.h — truy cập thanh ghi word 32 bit (APB yêu cầu căn 4 byte, PSTRB đầy đủ).
 * Tác giả: Phạm Chí Đạt.
 * Khi dựng cho máy chủ (FW_HOST, harness kiểm thử) các hàm gọi mô hình mềm host_rd32/host_wr32. */
#ifndef FW_MMIO_H
#define FW_MMIO_H

#include <stdint.h>

#ifdef FW_HOST
uint32_t host_rd32(uintptr_t addr);
void host_wr32(uintptr_t addr, uint32_t value);
void host_jump(uint32_t entry) __attribute__((noreturn));
static inline uint32_t rd32(uintptr_t addr) { return host_rd32(addr); }
static inline void wr32(uintptr_t addr, uint32_t value) { host_wr32(addr, value); }
#else
static inline uint32_t rd32(uintptr_t addr) { return *(volatile uint32_t *)addr; }
static inline void wr32(uintptr_t addr, uint32_t value) { *(volatile uint32_t *)addr = value; }
#endif

/* Đọc, sửa các bit trong mask, ghi lại. */
static inline void rmw32(uintptr_t addr, uint32_t mask, uint32_t value) {
  wr32(addr, (rd32(addr) & ~mask) | (value & mask));
}

/* Truy cập byte vào bộ nhớ (SRAM, ROM); harness đổi sang mảng của máy chủ. */
#ifdef FW_HOST
volatile uint8_t *host_mem8(uint32_t addr);
#define FW_MEM8(addr) (*host_mem8((uint32_t)(addr)))
#else
#define FW_MEM8(addr) (*(volatile uint8_t *)(uintptr_t)(addr))
#endif

#endif /* FW_MMIO_H */
