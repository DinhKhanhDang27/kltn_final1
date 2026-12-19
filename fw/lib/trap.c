/* trap.c — trình báo ngoại lệ mặc định (ERR-007 của BLK-BOOT-001): in mã ra UART rồi dừng.
 * Tác giả: Phạm Chí Đạt. Ứng dụng có thể định nghĩa lại (hàm yếu). */
#include "uart.h"

__attribute__((weak, noreturn)) void fw_exception(uint32_t mcause, uint32_t mepc, uint32_t mtval) {
  uart_puts("\r\nexc cause=");
  uart_put_hex(mcause, 8);
  uart_puts(" pc=");
  uart_put_hex(mepc, 8);
  uart_puts(" tval=");
  uart_put_hex(mtval, 8);
  uart_puts("\r\n");
  for (;;) {
    __asm__ volatile("wfi");
  }
}
