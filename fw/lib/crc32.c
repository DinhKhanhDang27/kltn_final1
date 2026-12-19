/* crc32.c — CRC32 từng bit, không bảng (nhỏ: bootloader phải vừa ROM, REQ-PPA-001).
 * Tác giả: Phạm Chí Đạt. */
#include "crc32.h"

uint32_t crc32_update(uint32_t state, const uint8_t *data, uint32_t n) {
  while (n--) {
    state ^= *data++;
    for (int i = 0; i < 8; i++) {
      state = (state >> 1) ^ (0xEDB88320u & (0u - (state & 1u)));
    }
  }
  return state;
}

uint32_t crc32(const uint8_t *data, uint32_t n) {
  return crc32_final(crc32_update(CRC32_INIT, data, n));
}
