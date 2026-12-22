/* uart.c — UART0 thăm dò. Tác giả: Phạm Chí Đạt. */
#include "uart.h"

#include "mmio.h"
#ifdef CONSOLE_JTAG
#include "jcons.h"
#endif

#define UART_REG(off) (UART0_BASE + (off))

void uart_init(void) {
  wr32(UART_REG(UART_CTRL_OFFSET),
       (UART_NCO << UART_CTRL_NCO_SHIFT) | UART_CTRL_TX_EN_MASK | UART_CTRL_RX_EN_MASK);
}

void uart_putc(uint8_t c) {
#ifdef CONSOLE_JTAG
  jcons_putc(c); /* bản sao cho console JTAG (DE0-Nano không có cổng UART, D107) */
#endif
  while (rd32(UART_REG(UART_STATUS_OFFSET)) & UART_STATUS_TXFULL_MASK) {
  }
  wr32(UART_REG(UART_WDATA_OFFSET), c);
}

void uart_puts(const char *s) {
  while (*s) {
    uart_putc((uint8_t)*s++);
  }
}

void uart_put_hex(uint32_t v, int digits) {
  for (int i = digits - 1; i >= 0; i--) {
    uint32_t nib = (v >> (4 * i)) & 0xFu;
    uart_putc((uint8_t)(nib < 10 ? '0' + nib : 'a' + nib - 10));
  }
}

void uart_put_dec(uint32_t v) {
  char buf[10];
  int n = 0;
  do {
    buf[n++] = (char)('0' + v % 10u);
    v /= 10u;
  } while (v);
  while (n) {
    uart_putc((uint8_t)buf[--n]);
  }
}

int uart_getc_nb(void) {
  if (rd32(UART_REG(UART_STATUS_OFFSET)) & UART_STATUS_RXEMPTY_MASK) {
    return -1;
  }
  return (int)(rd32(UART_REG(UART_RDATA_OFFSET)) & UART_RDATA_DATA_MASK);
}

void uart_flush(void) {
  while (!(rd32(UART_REG(UART_STATUS_OFFSET)) & UART_STATUS_TXIDLE_MASK)) {
  }
}
