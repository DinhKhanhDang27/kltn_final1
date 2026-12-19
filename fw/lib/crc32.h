/* crc32.h — CRC-32/ISO-HDLC (đa thức 0xEDB88320 phản chiếu), trùng zlib.crc32 (REF-008).
 * Tác giả: Phạm Chí Đạt. */
#ifndef FW_CRC32_H
#define FW_CRC32_H

#include <stdint.h>

#define CRC32_INIT 0xFFFFFFFFu

/* Cập nhật trạng thái CRC (chưa xor cuối) với n byte; bắt đầu từ CRC32_INIT. */
uint32_t crc32_update(uint32_t state, const uint8_t *data, uint32_t n);

static inline uint32_t crc32_final(uint32_t state) { return state ^ 0xFFFFFFFFu; }

/* CRC32 của một vùng byte. */
uint32_t crc32(const uint8_t *data, uint32_t n);

#endif /* FW_CRC32_H */
