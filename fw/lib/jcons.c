/* jcons.c — console qua JTAG (bộ đệm vòng trong SRAM, D109). Tác giả: Phạm Chí Đạt. */
#include "jcons.h"

jcons_t jcons;

void jcons_putc(uint8_t c) {
  if (jcons.magic != JCONS_MAGIC) {
    jcons.size = JCONS_BUF_BYTES;
    jcons.wr = 0;
    jcons.magic = JCONS_MAGIC; /* ghi magic sau cùng: PC thấy magic thì size, wr đã hợp lệ */
  }
  uint32_t w = jcons.wr;
  jcons.buf[w % JCONS_BUF_BYTES] = c;
  jcons.wr = w + 1u; /* tăng sau khi byte đã nằm trong buf */
}
