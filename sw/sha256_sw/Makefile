# SHA-256 phần mềm trên Ibex Simple System (baseline, D15)
# Dùng: make ARCH=rv32imc_zicsr OPT=-O2 OUT=../../build/sw/sha_rv32imc_O2
#   (crt0, link.ld, simple_system_common.c lấy từ vendor/ibex, không chép vào dự án)
ARCH ?= rv32imc_zicsr
OPT  ?= -O2
OUT  ?= ../../build/sw/sha_$(ARCH)$(OPT)
CC   := riscv-none-elf-gcc
COMMON := ../../vendor/ibex/examples/sw/simple_system/common
CFLAGS := -march=$(ARCH) -mabi=ilp32 -static -mcmodel=medany -Wall -Wextra -g $(OPT) \
          -fvisibility=hidden -nostdlib -nostartfiles -ffreestanding -I$(COMMON) -I.
SRCS := main.c sha256.c $(COMMON)/simple_system_common.c $(COMMON)/crt0.S

all: $(OUT)/sha_bench.elf

vectors.h: gen_vectors.py
	python3 gen_vectors.py $@

$(OUT)/sha_bench.elf: $(SRCS) sha256.h vectors.h
	mkdir -p $(OUT)
	$(CC) $(CFLAGS) -T $(COMMON)/link.ld -Wl,--no-warn-rwx-segments $(SRCS) -o $@ -lgcc
	riscv-none-elf-objdump -d $@ > $(OUT)/sha_bench.dis
	riscv-none-elf-size $@ | tail -1

.PHONY: all
