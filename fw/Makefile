# fw/Makefile — dựng firmware: bootloader, ứng dụng thử selftest, ảnh ROM (.hex).
# Tác giả: Phạm Chí Đạt. Gọi từ gốc repo bằng `make fw`; kết quả trong build/fw/.
#
# Tham số cấu hình (một nguồn duy nhất, truyền cho C, assembly, script liên kết và romgen):
#   make fw SYS_CLK_HZ=40000000 ROM_BYTES=32768 ...
SYS_CLK_HZ     ?= 50000000
BAUD           ?= 115200
ROM_BYTES      ?= 16384
BOOT_MAX_BYTES ?= 4096
# SRAM_BYTES khớp SramWords của chip_de0nano (4096 word = 16 KB, D107)
SRAM_BYTES     ?= 16384
BOOTRAM_BYTES  ?= 2048
# Console của ứng dụng: jtag = uart_putc ghi thêm vào bộ đệm vòng jcons (đọc bằng jtag_tool.py console, D109);
# uart = chỉ UART. Bootloader luôn chỉ dùng UART.
CONSOLE        ?= jtag

ROOT := ..
OUT  ?= $(ROOT)/build/fw
CC   := riscv-none-elf-gcc
OBJCOPY := riscv-none-elf-objcopy
SIZE := riscv-none-elf-size
PY   := python3

CONFIG := -DSYS_CLK_HZ=$(SYS_CLK_HZ) -DBAUD=$(BAUD) -DROM_BYTES=$(ROM_BYTES) \
          -DBOOT_MAX_BYTES=$(BOOT_MAX_BYTES) -DSRAM_BYTES=$(SRAM_BYTES) -DBOOTRAM_BYTES=$(BOOTRAM_BYTES)
INCS   := -Icommon -Ilib -I$(ROOT)/sw/include
CFLAGS := -march=rv32imc_zicsr -mabi=ilp32 -Os -std=gnu11 -ffreestanding -fno-builtin-printf \
          -ffunction-sections -fdata-sections -Wall -Wextra -Werror $(CONFIG) $(INCS)
LDFLAGS = -nostdlib -nostartfiles -Wl,--gc-sections -Wl,--no-warn-rwx-segments -Wl,-z,max-page-size=256 -Wl,-Map=$(@:.elf=.map)

APP_FLAGS := $(if $(filter jtag,$(CONSOLE)),-DCONSOLE_JTAG,)
LIB_SRCS := $(wildcard lib/*.c)
COMMON   := common/crt0.S $(LIB_SRCS)

all: $(OUT)/rom_dev.hex $(OUT)/rom_demo.hex $(OUT)/selftest.img $(OUT)/hash.elf report

# Ghi lại cấu hình để dựng lại khi tham số đổi
$(OUT)/config.stamp: FORCE
	@mkdir -p $(OUT)
	@echo "$(CONFIG) $(APP_FLAGS)" | cmp -s - $@ || echo "$(CONFIG) $(APP_FLAGS)" > $@
FORCE:

# Script liên kết đi qua cpp để lấy tham số từ soc_map.h
$(OUT)/%.ld: common/%.ld common/soc_map.h $(OUT)/config.stamp
	$(CC) -E -P -x c $(CONFIG) -Icommon $< -o $@

$(OUT)/boot.elf: boot/bootloader.c $(COMMON) $(OUT)/link_rom.ld common/boot_proto.h $(OUT)/config.stamp
	$(CC) $(CFLAGS) $(LDFLAGS) -T $(OUT)/link_rom.ld boot/bootloader.c $(COMMON) -lgcc -o $@

$(OUT)/selftest.elf: apps/selftest/main.c $(COMMON) $(OUT)/link_sram.ld $(OUT)/config.stamp
	$(CC) $(CFLAGS) $(APP_FLAGS) $(LDFLAGS) -T $(OUT)/link_sram.ld apps/selftest/main.c $(COMMON) -lgcc -o $@

$(OUT)/selftest_rom.elf: apps/selftest/main.c $(COMMON) $(OUT)/link_app_rom.ld $(OUT)/config.stamp
	$(CC) $(CFLAGS) $(APP_FLAGS) $(LDFLAGS) -T $(OUT)/link_app_rom.ld apps/selftest/main.c $(COMMON) -lgcc -o $@

# Ứng dụng băm file gửi từ PC (jtag_tool.py hash); -O2 như số đo phần mềm trong results/sw/sha256_sw.
# Không dùng console JTAG (bỏ jcons 1 KB để bộ đệm dữ liệu được 10 KB).
SHA_SW := $(ROOT)/sw/sha256_sw
HASH_SRCS := apps/hash/main.c apps/hash/sha256_compress.S $(SHA_SW)/sha256.c
$(OUT)/hash.elf: $(HASH_SRCS) $(SHA_SW)/sha256.h $(COMMON) $(OUT)/link_sram.ld $(OUT)/config.stamp
	$(CC) $(CFLAGS) -O2 -I$(SHA_SW) $(LDFLAGS) -T $(OUT)/link_sram.ld $(HASH_SRCS) $(COMMON) -lgcc -o $@

# Ảnh nạp UART của ứng dụng chạy từ SRAM (nạp bằng sw/pc_app/boot_tool.py)
$(OUT)/selftest.img: $(OUT)/selftest.elf
	$(OBJCOPY) -O binary $< $@

ROMGEN := $(PY) $(ROOT)/util/romgen.py --rom-bytes $(ROM_BYTES) --app-offset $(BOOT_MAX_BYTES)

# ROM phát triển: chỉ bootloader. ROM demo: bootloader + ứng dụng nhúng.
$(OUT)/rom_dev.hex: $(OUT)/boot.elf $(ROOT)/util/romgen.py
	$(ROMGEN) --boot $< -o $@
$(OUT)/rom_demo.hex: $(OUT)/boot.elf $(OUT)/selftest_rom.elf $(ROOT)/util/romgen.py
	$(ROMGEN) --boot $< --app $(OUT)/selftest_rom.elf -o $@

report: $(OUT)/boot.elf $(OUT)/selftest.elf $(OUT)/selftest_rom.elf
	@$(SIZE) $^
	@echo "ảnh nạp selftest.img: $$(stat -c %s $(OUT)/selftest.img) byte"

.PHONY: all report FORCE
