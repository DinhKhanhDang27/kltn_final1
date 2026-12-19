/* uart.h — điều khiển UART0 bằng thăm dò (polling). Tác giả: Phạm Chí Đạt.
 * Baud đặt qua CTRL.nco = 2^20 * BAUD / SYS_CLK_HZ (rtl/uart/uart_regs.yml). */
#ifndef FW_UART_H
#define FW_UART_H

#include <stdint.h>

#include "soc_map.h"
#include "uart_regs.h"

/* Giá trị NCO làm tròn gần nhất; phải vừa 16 bit. */
#define UART_NCO ((uint32_t)((((uint64_t)BAUD << 20) + SYS_CLK_HZ / 2u) / SYS_CLK_HZ))
_Static_assert(UART_NCO > 0 && UART_NCO < 65536, "NCO của UART ngoài dải 16 bit: kiểm BAUD và SYS_CLK_HZ");

/* Đặt baud theo BAUD/SYS_CLK_HZ và bật TX, RX. */
void uart_init(void);
/* Gửi một byte (chờ khi FIFO TX đầy). */
void uart_putc(uint8_t c);
/* Gửi chuỗi kết thúc bằng NUL. */
void uart_puts(const char *s);
/* Gửi `digits` chữ số hex viết thường của v (1..8). */
void uart_put_hex(uint32_t v, int digits);
/* Gửi số thập phân không dấu. */
void uart_put_dec(uint32_t v);
/* Nhận một byte không chờ: trả 0..255, hoặc -1 nếu FIFO RX rỗng. */
int uart_getc_nb(void);
/* Chờ phát hết (TX rỗng và rảnh). */
void uart_flush(void);

#endif /* FW_UART_H */
