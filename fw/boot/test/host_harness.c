/* host_harness.c — chạy bootloader C thật (fw/boot/bootloader.c, lib/uart.c, lib/crc32.c) trên máy chủ để kiểm giao thức
 * khi chưa có SoC mô phỏng. Phần cứng được thay bằng mô hình mềm mức thanh ghi:
 *   - UART0: STATUS (RXEMPTY, TXIDLE), RDATA, WDATA; hàng đợi nhận do PC (Python) cấp.
 *   - SYSCTRL: RESET_CAUSE (w1c), BOOT_MODE, SCRATCH0/1.   - TIMER: WDT_CTRL.active, WDT_PET (đếm số lần pet).
 *   - ROM và SRAM là mảng của máy chủ; địa chỉ firmware ánh xạ qua host_mem8.
 * Thời gian là ẢO và tất định: bộ đếm chu kỳ chỉ nhảy khi Python gửi khung 'T'. Mỗi lần firmware đọc bộ đếm chu kỳ
 * (host_cycles) mà hàng đợi nhận rỗng, harness báo rảnh ('I') và chờ khung kế tiếp của Python.
 *
 * Khung vào (stdin):  'D' u32 n + n byte (dữ liệu UART từ PC)   'T' u32 us (trôi thời gian ảo)
 *                     'M' u32 addr u32 n (đọc bộ nhớ)           'R' (đọc trạng thái SYSCTRL, số lần pet)   'Q' (thoát)
 * Khung ra (stdout):  'U' u32 n + n byte (UART gửi ra)  'I' (rảnh, đang chờ)  'M' u32 n + n byte
 *                     'R' 5 x u32 (RESET_CAUSE, SCRATCH0, SCRATCH1, pets, wdt_active)
 *                     'J' u32 entry (bootloader nhảy; rồi thoát)
 * Tham số dòng lệnh: --cause N --boot-sel N --s0 N --s1 N --wdt N --rom FILE (nạp nhị phân vào ROM từ địa chỉ 0).
 *
 * Tác giả: Phạm Chí Đạt.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "mmio.h"
#include "soc_map.h"
#include "sysctrl_regs.h"
#include "timer.h"
#include "uart.h"

int bootloader_main(void);

static uint8_t rom[ROM_BYTES];
static uint8_t sram[SRAM_BYTES];
static uint8_t rxq[1 << 20];
static uint32_t rx_head, rx_tail;
static uint8_t txbuf[4096];
static uint32_t tx_len;
static uint32_t vt; /* chu kỳ ảo */
static uint32_t reg_cause, reg_boot_sel, reg_s0, reg_s1, wdt_active, pets;

static void die(const char *msg, uint32_t v) {
  fprintf(stderr, "harness: %s 0x%08x\n", msg, v);
  exit(2);
}

static void put_u32(uint32_t v) { fwrite(&v, 4, 1, stdout); }
static void frame(char type, const void *data, uint32_t n, int with_len) {
  fputc(type, stdout);
  if (with_len) {
    put_u32(n);
  }
  if (n) {
    fwrite(data, 1, n, stdout);
  }
  fflush(stdout);
}
static void flush_tx(void) {
  if (tx_len) {
    frame('U', txbuf, tx_len, 1);
    tx_len = 0;
  }
}
static uint32_t get_u32(void) {
  uint32_t v;
  if (fread(&v, 4, 1, stdin) != 1) {
    exit(0);
  }
  return v;
}

volatile uint8_t *host_mem8(uint32_t a) {
  if (a < ROM_BYTES) {
    return &rom[a];
  }
  if (a >= SRAM_BASE && a - SRAM_BASE < SRAM_BYTES) {
    return &sram[a - SRAM_BASE];
  }
  die("truy cập bộ nhớ ngoài ROM/SRAM", a);
  return 0;
}

static void report_regs(void) {
  uint32_t r[5] = {reg_cause, reg_s0, reg_s1, pets, wdt_active};
  fputc('R', stdout);
  fwrite(r, 4, 5, stdout);
  fflush(stdout);
}

static void serve_after_jump(void) {
  for (;;) { /* sau khi nhảy: chỉ còn phục vụ truy vấn bộ nhớ/thanh ghi cho tới khi Python đóng */
    int t = fgetc(stdin);
    if (t == EOF || t == 'Q') {
      exit(0);
    }
    if (t == 'M') {
      uint32_t addr = get_u32(), n = get_u32();
      fputc('M', stdout);
      put_u32(n);
      for (uint32_t i = 0; i < n; i++) {
        fputc(*host_mem8(addr + i), stdout);
      }
      fflush(stdout);
    } else if (t == 'R') {
      report_regs();
    } else {
      die("sau khi nhảy chỉ nhận khung M, R, Q", (uint32_t)t);
    }
  }
}

void host_jump(uint32_t entry) {
  flush_tx();
  fputc('J', stdout);
  put_u32(entry);
  fflush(stdout);
  serve_after_jump();
  exit(0);
}

/* Firmware đang chờ: báo rảnh rồi xử lý khung của Python cho tới khi có dữ liệu hoặc thời gian trôi. */
static void wait_input(void) {
  flush_tx();
  fputc('I', stdout);
  fflush(stdout);
  for (;;) {
    int t = fgetc(stdin);
    if (t == EOF || t == 'Q') {
      exit(0);
    }
    if (t == 'D') {
      uint32_t n = get_u32();
      for (uint32_t i = 0; i < n; i++) {
        int c = fgetc(stdin);
        if (c == EOF) {
          exit(0);
        }
        rxq[(rx_tail++) & (sizeof rxq - 1)] = (uint8_t)c;
      }
      return;
    }
    if (t == 'T') {
      vt += get_u32() * CYCLES_PER_US;
      return;
    }
    if (t == 'M') {
      uint32_t addr = get_u32(), n = get_u32();
      fputc('M', stdout);
      put_u32(n);
      for (uint32_t i = 0; i < n; i++) {
        fputc(*host_mem8(addr + i), stdout);
      }
      fflush(stdout);
      continue;
    }
    if (t == 'R') {
      report_regs();
      continue;
    }
    die("khung không hợp lệ", (uint32_t)t);
  }
}

uint32_t host_cycles(void) {
  if (rx_head == rx_tail) {
    wait_input();
  }
  return vt;
}

uint32_t host_rd32(uintptr_t a) {
  if (a == UART0_BASE + UART_STATUS_OFFSET) {
    return UART_STATUS_TXIDLE_MASK | UART_STATUS_TXEMPTY_MASK | (rx_head == rx_tail ? UART_STATUS_RXEMPTY_MASK : 0);
  }
  if (a == UART0_BASE + UART_RDATA_OFFSET) {
    return rx_head == rx_tail ? 0 : rxq[(rx_head++) & (sizeof rxq - 1)];
  }
  if (a == UART0_BASE + UART_CTRL_OFFSET) {
    return 0;
  }
  if (a == SYSCTRL_BASE + SYSCTRL_RESET_CAUSE_OFFSET) {
    return reg_cause;
  }
  if (a == SYSCTRL_BASE + SYSCTRL_BOOT_MODE_OFFSET) {
    return reg_boot_sel;
  }
  if (a == SYSCTRL_BASE + SYSCTRL_SCRATCH0_OFFSET) {
    return reg_s0;
  }
  if (a == SYSCTRL_BASE + SYSCTRL_SCRATCH1_OFFSET) {
    return reg_s1;
  }
  if (a == TIMER_BASE + TIMER_WDT_CTRL_OFFSET) {
    return wdt_active ? TIMER_WDT_CTRL_ACTIVE_MASK : 0;
  }
  die("đọc thanh ghi không có trong mô hình", (uint32_t)a);
  return 0;
}

void host_wr32(uintptr_t a, uint32_t v) {
  if (a == UART0_BASE + UART_WDATA_OFFSET) {
    if (tx_len == sizeof txbuf) {
      flush_tx();
    }
    txbuf[tx_len++] = (uint8_t)v;
  } else if (a == UART0_BASE + UART_CTRL_OFFSET) {
    /* bỏ qua: kiểm nco ở test khác */
  } else if (a == SYSCTRL_BASE + SYSCTRL_RESET_CAUSE_OFFSET) {
    reg_cause &= ~v; /* w1c */
  } else if (a == SYSCTRL_BASE + SYSCTRL_SCRATCH0_OFFSET) {
    reg_s0 = v;
  } else if (a == SYSCTRL_BASE + SYSCTRL_SCRATCH1_OFFSET) {
    reg_s1 = v;
  } else if (a == TIMER_BASE + TIMER_WDT_PET_OFFSET) {
    if (v == TIMER_WDT_PET_MAGIC) {
      pets++;
    }
  } else {
    die("ghi thanh ghi không có trong mô hình", (uint32_t)a);
  }
}

int main(int argc, char **argv) {
  for (int i = 1; i + 1 < argc; i += 2) {
    const char *k = argv[i];
    uint32_t v = (uint32_t)strtoul(argv[i + 1], 0, 0);
    if (!strcmp(k, "--cause")) {
      reg_cause = v;
    } else if (!strcmp(k, "--boot-sel")) {
      reg_boot_sel = v;
    } else if (!strcmp(k, "--s0")) {
      reg_s0 = v;
    } else if (!strcmp(k, "--s1")) {
      reg_s1 = v;
    } else if (!strcmp(k, "--wdt")) {
      wdt_active = v;
    } else if (!strcmp(k, "--rom")) {
      FILE *f = fopen(argv[i + 1], "rb");
      if (!f || fread(rom, 1, sizeof rom, f) == 0) {
        die("không đọc được --rom", 0);
      }
      fclose(f);
    } else {
      die("tham số lạ", 0);
    }
  }
  memset(sram, 0xA5, sizeof sram); /* SRAM không xóa sau reset: nội dung bẩn có chủ đích */
  bootloader_main();
  return 0;
}
