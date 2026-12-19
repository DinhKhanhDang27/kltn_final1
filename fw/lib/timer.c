/* timer.c — trễ bận bằng mcycle. Tác giả: Phạm Chí Đạt. */
#include "timer.h"

void delay_cycles(uint32_t cycles) {
  uint32_t start = fw_cycles();
  while (cycles_since(start) < cycles) {
    wdt_pet_if_active();
  }
}
