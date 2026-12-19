/* bootloader.c — bộ khởi động trong BootROM theo BLK-BOOT-001 (D77, D80, D81).
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Trình tự (REQ-BOOT-002, 003): đọc và in lý do reset, đọc SYSCTRL (BOOT_MODE, SCRATCH0/1), xóa SCRATCH0
 * ngay, rồi chọn nguồn: (1) bàn giao JTAG, (2) ở lại bộ nạp UART nếu SW[17] = 1 hoặc SCRATCH0 = STAY_LOADER
 * hoặc ROM không có ứng dụng nhúng hợp lệ, (3) ngược lại chạy ứng dụng nhúng.
 *
 * Giao thức nạp UART: docs/system/boot_spec.md mục "Giao thức nạp UART"; hằng số trong boot_proto.h.
 * Quy ước thêm của bản cài đặt (đã ghi vào SPEC):
 *  - Board gửi byte 'C' ngay khi vào bộ nạp rồi cứ mỗi READY_PERIOD_MS; văn bản của board không chứa 'C' hoa.
 *  - Header sai thì xả đầu vào tới khi im lặng DRAIN_QUIET_MS rồi mới gửi CAN + mã lỗi.
 *  - Khối đúng nhưng trùng seq của khối vừa nhận (PC mất ACK) thì ACK lại, không ghi lại.
 *  - Khối có len ngoài 1..BLOCK_MAX, sai CRC, sai seq hoặc vượt length: xả đầu vào, gửi NAK seq; sau
 *    RETRY_MAX lần lỗi liên tiếp, gửi CAN ERR_SEQ thay cho NAK thứ RETRY_MAX và quay lại chờ header.
 *  - END trước khi đủ length: CAN ERR_LENGTH. Khối làm vượt length được coi là khối lỗi (NAK).
 *  - Vòng chờ nào cũng nạp lại watchdog nếu nó đang bật (REQ-BOOT-007); bootloader không bao giờ bật nó.
 *  - Không tự thoát khỏi bộ nạp vì hết thời gian (REQ-BOOT-006): chỉ thoát khi có ảnh hợp lệ.
 */
#include <stdint.h>

#include "boot_proto.h"
#include "crc32.h"
#include "mmio.h"
#include "soc_map.h"
#include "sysctrl_regs.h"
#include "timer.h"
#include "uart.h"

#define SYSCTRL_REG(off) (SYSCTRL_BASE + (off))

/* Cửa sổ nạp cho phép: [SRAM_BASE, BOOTRAM_BASE) (D59). SDRAM chưa có trong cấu hình hiện tại. */
#define WINDOW_BASE  SRAM_BASE
#define WINDOW_END   BOOTRAM_BASE
#define WINDOW_BYTES (WINDOW_END - WINDOW_BASE)

#ifndef APP_CHECK_CRC
#define APP_CHECK_CRC 1
#endif

#define MS(n) ((uint32_t)(n) * CYCLES_PER_MS)

static uint8_t block_buf[BLOCK_MAX];

/* ---- tiện ích ---------------------------------------------------------------------------------------------- */

static uint32_t le32(const uint8_t *p) {
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint32_t mem_le32(uint32_t addr) {
  return (uint32_t)FW_MEM8(addr) | ((uint32_t)FW_MEM8(addr + 1) << 8) | ((uint32_t)FW_MEM8(addr + 2) << 16) |
         ((uint32_t)FW_MEM8(addr + 3) << 24);
}

static uint32_t mem_crc32(uint32_t addr, uint32_t n) {
  return crc32((const uint8_t *)&FW_MEM8(addr), n);
}

/* Đoạn [addr, addr + n) nằm trọn trong cửa sổ nạp (n > 0, không tràn số học 32 bit). */
static int in_window(uint32_t addr, uint32_t n) {
  uint32_t end = addr + n;
  return end >= addr && addr >= WINDOW_BASE && end <= WINDOW_END;
}

/* Nhận một byte; trả -1 nếu quá timeout_ms (0 = chờ mãi). Nạp lại watchdog trong lúc chờ. */
static int rx_byte(uint32_t timeout_ms) {
  uint32_t start = fw_cycles();
  for (;;) {
    int c = uart_getc_nb();
    if (c >= 0) {
      return c;
    }
    wdt_pet_if_active();
    if (timeout_ms && cycles_since(start) >= MS(timeout_ms)) {
      return -1;
    }
  }
}

/* Bỏ mọi byte đang tới cho đến khi đường nhận im lặng DRAIN_QUIET_MS. */
static void drain_rx(void) {
  while (rx_byte(DRAIN_QUIET_MS) >= 0) {
  }
}

static void send_can(uint32_t err) {
  uart_putc(CTL_CAN);
  uart_putc((uint8_t)err);
}

/* Từ chối: xả đầu vào rồi báo CAN + mã (header sai, hủy phiên). */
static void reject(uint32_t err) {
  drain_rx();
  send_can(err);
}

/* Nhảy tới ảnh đã nạp hoặc ứng dụng nhúng. Không trở về. */
static void __attribute__((noreturn)) boot_run(uint32_t entry) {
  uart_flush();
#ifdef FW_HOST
  host_jump(entry);
#else
  /* fence.i (Zifencei) viết bằng mã máy vì -march không có zifencei: REQ-BOOT-011. */
  __asm__ volatile(".word 0x0000100f" ::: "memory");
  ((void (*)(void))entry)();
  for (;;) {
  }
#endif
}

/* ---- ứng dụng nhúng (REQ-BOOT-010) ------------------------------------------------------------------------ */

/* Trả entry của ứng dụng nhúng nếu hợp lệ, ngược lại 0. */
static uint32_t app_find(void) {
  const uint32_t hdr = ROM_BASE + APP_OFFSET;
  const uint32_t code = hdr + APP_CODE_GAP;
  if (ROM_BYTES < APP_OFFSET + APP_CODE_GAP + 4u || mem_le32(hdr) != APP_MAGIC) {
    return 0;
  }
  uint32_t entry = mem_le32(hdr + 4);
  uint32_t len = mem_le32(hdr + 8);
  if (len == 0 || len > ROM_BYTES - APP_OFFSET - APP_CODE_GAP || (entry & 3u) || entry < code ||
      entry >= code + len) {
    return 0;
  }
  if (APP_CHECK_CRC && mem_crc32(code, len) != mem_le32(hdr + 12)) {
    return 0;
  }
  return entry;
}

/* ---- bộ nạp UART ------------------------------------------------------------------------------------------ */

/* Nhận n byte với timeout giữa hai byte; trả 0 nếu đủ, -1 nếu hết thời gian. */
static int rx_bytes(uint8_t *dst, uint32_t n) {
  for (uint32_t i = 0; i < n; i++) {
    int c = rx_byte(BYTE_TIMEOUT_MS);
    if (c < 0) {
      return -1;
    }
    dst[i] = (uint8_t)c;
  }
  return 0;
}

/* Kiểm header, trả 0 nếu hợp lệ hoặc mã lỗi ERR_*. */
static uint32_t header_check(const uint8_t *h) {
  uint32_t load = le32(h + HDR_OFF_LOAD);
  uint32_t entry = le32(h + HDR_OFF_ENTRY);
  uint32_t length = le32(h + HDR_OFF_LENGTH);
  if (le32(h + HDR_OFF_MAGIC) != BOOT_MAGIC) {
    return ERR_MAGIC;
  }
  if (crc32(h, HDR_OFF_HDR_CRC) != le32(h + HDR_OFF_HDR_CRC)) {
    return ERR_HDR_CRC;
  }
  if (length == 0 || length > WINDOW_BYTES) {
    return ERR_LENGTH;
  }
  if ((load & 3u) || !in_window(load, length)) {
    return ERR_RANGE;
  }
  if ((entry & 3u) || entry < load || entry - load >= length) {
    return ERR_ENTRY;
  }
  return 0;
}

/* Một phiên nạp: trả entry khi ảnh đúng (đã gửi ACK "GO"), hoặc 0 khi phiên bị hủy (đã gửi CAN). */
static uint32_t session(void) {
  uint8_t hdr[HDR_BYTES];
  int c;

  /* Chờ byte đầu của header, gửi 'C' mỗi READY_PERIOD_MS. */
  uart_putc(CTL_READY);
  uint32_t last = fw_cycles();
  for (;;) {
    c = uart_getc_nb();
    if (c >= 0) {
      break;
    }
    wdt_pet_if_active();
    if (cycles_since(last) >= MS(READY_PERIOD_MS)) {
      uart_putc(CTL_READY);
      last = fw_cycles();
    }
  }
  hdr[0] = (uint8_t)c;
  if (rx_bytes(hdr + 1, HDR_BYTES - 1) < 0) {
    send_can(ERR_TIMEOUT);
    return 0;
  }
  uint32_t err = header_check(hdr);
  if (err) {
    reject(err);
    return 0;
  }
  const uint32_t load = le32(hdr + HDR_OFF_LOAD);
  const uint32_t entry = le32(hdr + HDR_OFF_ENTRY);
  const uint32_t length = le32(hdr + HDR_OFF_LENGTH);
  const uint32_t img_crc = le32(hdr + HDR_OFF_IMG_CRC);
  uart_putc(CTL_ACK);

  uint32_t received = 0;
  uint8_t seq_exp = 0;
  uint32_t fails = 0;
  for (;;) {
    c = rx_byte(BYTE_TIMEOUT_MS);
    if (c < 0) {
      send_can(ERR_TIMEOUT);
      return 0;
    }
    if (c == CTL_END) {
      if (received != length) {
        reject(ERR_LENGTH);
        return 0;
      }
      break;
    }
    if (c != CTL_STX) {
      continue; /* nhiễu giữa hai khối: bỏ qua */
    }
    uint8_t meta[3]; /* seq, len thấp, len cao */
    if (rx_bytes(meta, 3) < 0) {
      send_can(ERR_TIMEOUT);
      return 0;
    }
    const uint8_t seq = meta[0];
    const uint32_t len = (uint32_t)meta[1] | ((uint32_t)meta[2] << 8);
    int ok = 0;
    int dup = 0;
    if (len >= 1 && len <= BLOCK_MAX) {
      uint8_t tail[4];
      if (rx_bytes(block_buf, len) < 0 || rx_bytes(tail, 4) < 0) {
        send_can(ERR_TIMEOUT);
        return 0;
      }
      uint32_t crc = crc32_update(CRC32_INIT, meta, 3);
      crc = crc32_final(crc32_update(crc, block_buf, len));
      if (crc == le32(tail)) {
        if (seq == seq_exp && received + len <= length) {
          ok = 1;
        } else if (seq == (uint8_t)(seq_exp - 1u) && received != 0) {
          dup = 1;
        }
      }
    } else {
      drain_rx();
    }
    if (ok) {
      for (uint32_t i = 0; i < len; i++) {
        FW_MEM8(load + received + i) = block_buf[i];
      }
      received += len;
      seq_exp++;
    }
    if (ok || dup) {
      fails = 0;
      uart_putc(CTL_ACK);
      uart_putc(seq);
      continue;
    }
    if (++fails >= RETRY_MAX) {
      send_can(ERR_SEQ);
      return 0;
    }
    uart_putc(CTL_NAK);
    uart_putc(seq);
  }

  if (mem_crc32(load, length) != img_crc) {
    send_can(ERR_IMG_CRC);
    return 0;
  }
  uart_putc(CTL_ACK);
  uart_puts("GO");
  return entry;
}

static void __attribute__((noreturn)) loader(void) {
  for (;;) {
    uint32_t entry = session();
    if (entry) {
      boot_run(entry);
    }
  }
}

/* ---- chọn nguồn ------------------------------------------------------------------------------------------- */

static void print_reset_cause(uint32_t cause) {
  static const char *const names[] = {"por", "wdt", "sw", "dm"};
  uart_puts("reset:");
  if (!(cause & 0xFu)) {
    uart_puts(" none");
  }
  for (int i = 0; i < 4; i++) {
    if (cause & (1u << i)) {
      uart_putc(' ');
      uart_puts(names[i]);
    }
  }
  uart_puts("\r\n");
}

int main(void) {
  uart_init();
  uart_puts("\r\nsvp-boot 1\r\n");

  const uint32_t cause = rd32(SYSCTRL_REG(SYSCTRL_RESET_CAUSE_OFFSET)) & 0xFu;
  const uint32_t boot_sel = (rd32(SYSCTRL_REG(SYSCTRL_BOOT_MODE_OFFSET)) & SYSCTRL_BOOT_MODE_BOOT_SEL_MASK) ? 1u : 0u;
  const uint32_t s0 = rd32(SYSCTRL_REG(SYSCTRL_SCRATCH0_OFFSET));
  const uint32_t s1 = rd32(SYSCTRL_REG(SYSCTRL_SCRATCH1_OFFSET));
  print_reset_cause(cause);
  wr32(SYSCTRL_REG(SYSCTRL_RESET_CAUSE_OFFSET), cause); /* w1c: chỉ xóa các cờ đã in */
  wr32(SYSCTRL_REG(SYSCTRL_SCRATCH0_OFFSET), 0);        /* INV-002: cờ chỉ có tác dụng một lần */

  if (s0 == JTAG_HANDOFF) {
    if (!(s1 & 3u) && in_window(s1, 4)) {
      uart_puts("jtag\r\n");
      boot_run(s1);
    }
    uart_puts("jtag entry bad\r\n"); /* ERR-006 */
  } else if (!boot_sel && s0 != STAY_LOADER) {
    uint32_t entry = app_find();
    if (entry) {
      uart_puts("app\r\n");
      boot_run(entry);
    }
    uart_puts("no app\r\n"); /* ERR-008 */
  }
  uart_puts("uart\r\n");
  loader();
}
