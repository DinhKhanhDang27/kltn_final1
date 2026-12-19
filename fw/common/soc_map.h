/* soc_map.h — bản đồ địa chỉ và tham số cấu hình cho firmware.
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Địa chỉ viết tay theo docs/system/soc_spec.md mục "Bản đồ địa chỉ" (nguồn tạm thời, TBD-SOC-002);
 * khi có top_*.yml thì file này phải được sinh ra từ đó. Offset thanh ghi KHÔNG khai báo ở đây:
 * lấy từ sw/include/<ip>_regs.h do reggen sinh (D25).
 *
 * File này được dùng cả cho C, assembly và script liên kết (qua bộ tiền xử lý), nên chỉ chứa #define
 * với hằng số nguyên thuần, không hậu tố.
 *
 * Tham số cấu hình do fw/Makefile truyền bằng -D (một nguồn duy nhất, không có giá trị mặc định ở đây):
 *   SYS_CLK_HZ     tần số clk_sys (Hz)
 *   BAUD           baud UART của bootloader và ứng dụng
 *   ROM_BYTES      kích thước BootROM (RomBytes)
 *   BOOT_MAX_BYTES phần ROM dành cho bootloader (BootMaxBytes); ứng dụng nhúng bắt đầu ở đây (AppOffset)
 *   SRAM_BYTES     kích thước SRAM (SramBytes)
 *   BOOTRAM_BYTES  vùng đỉnh SRAM dành cho dữ liệu và ngăn xếp của bootloader (BootRamBytes)
 */
#ifndef SOC_MAP_H
#define SOC_MAP_H

#if !defined(SYS_CLK_HZ) || !defined(BAUD) || !defined(ROM_BYTES) || !defined(BOOT_MAX_BYTES) || \
    !defined(SRAM_BYTES) || !defined(BOOTRAM_BYTES)
#error "thiếu tham số cấu hình: dựng bằng fw/Makefile (make fw)"
#endif

#define ROM_BASE   0x00000000
#define SRAM_BASE  0x10000000
#define APB_BASE   0x40000000

#define UART0_BASE   (APB_BASE + 0x0000)
#define GPIO_BASE    (APB_BASE + 0x1000)
#define TIMER_BASE   (APB_BASE + 0x2000)
#define SYSCTRL_BASE (APB_BASE + 0x6000)
#define CLUSTER_BASE (APB_BASE + 0x7000)
#define INTMAP_BASE  (APB_BASE + 0x8000)
#define DMA_BASE     0x50010000

#define SRAM_END     (SRAM_BASE + SRAM_BYTES)
#define BOOTRAM_BASE (SRAM_END - BOOTRAM_BYTES)
#define APP_OFFSET   BOOT_MAX_BYTES

#endif /* SOC_MAP_H */
