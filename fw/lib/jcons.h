/* jcons.h — console qua JTAG: bộ đệm vòng trong SRAM, PC đọc qua cầu JTAG → AXI (D109). Tác giả: Phạm Chí Đạt.
 *
 * Bố cục (little-endian, căn 4 byte), biến toàn cục `jcons` (jtag_tool.py tìm địa chỉ qua ký hiệu trong ELF):
 *   +0  magic  JCONS_MAGIC khi đã khởi tạo
 *   +4  size   số byte của buf (JCONS_BUF_BYTES)
 *   +8  wr     tổng số byte đã ghi từ lúc khởi tạo (tăng mãi, quấn 2^32); byte thứ k nằm ở buf[k % size]
 *   +12 buf    dữ liệu
 * Bộ đệm ghi đè khi đầy: PC đọc chậm thì mất byte cũ (phát hiện được vì wr - đã_đọc > size).
 * Bật bằng -DCONSOLE_JTAG (fw/Makefile, CONSOLE=jtag): khi đó uart_putc ghi cả vào jcons. */
#ifndef FW_JCONS_H
#define FW_JCONS_H

#include <stdint.h>

#define JCONS_MAGIC     0x4E4F434Au /* "JCON" */
#define JCONS_BUF_BYTES 1024u

typedef struct {
  volatile uint32_t magic;
  volatile uint32_t size;
  volatile uint32_t wr;
  volatile uint8_t buf[JCONS_BUF_BYTES];
} jcons_t;

extern jcons_t jcons;

/* Ghi một byte vào bộ đệm (tự khởi tạo ở lần đầu). */
void jcons_putc(uint8_t c);

#endif /* FW_JCONS_H */
