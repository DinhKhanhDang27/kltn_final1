/* link_rom.ld — bố cục bootloader: mã ở ROM 0x0, .data/.bss/ngăn xếp ở BootRam (đỉnh SRAM).
 * Tác giả: Phạm Chí Đạt. Tiền xử lý bằng cpp (fw/Makefile) để lấy tham số từ soc_map.h. */
#include "soc_map.h"

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
  ROM (rx)  : ORIGIN = ROM_BASE,    LENGTH = BOOT_MAX_BYTES
  RAM (rwx) : ORIGIN = BOOTRAM_BASE, LENGTH = BOOTRAM_BYTES
}

SECTIONS
{
  .text : ALIGN(256)
  {
    _vectors = .;
    KEEP(*(.vectors))
    . = _vectors + 0x80;
    KEEP(*(.text.reset))
    *(.text .text.*)
    *(.rodata .rodata.*)
    *(.srodata .srodata.*)
    . = ALIGN(4);
  } > ROM

  _sidata = LOADADDR(.data);
  .data : ALIGN(4)
  {
    _sdata = .;
    *(.data .data.*)
    *(.sdata .sdata.*)
    . = ALIGN(4);
    _edata = .;
  } > RAM AT > ROM

  .bss (NOLOAD) : ALIGN(4)
  {
    _sbss = .;
    *(.bss .bss.*)
    *(.sbss .sbss.*)
    *(COMMON)
    . = ALIGN(4);
    _ebss = .;
  } > RAM

  _stack_top = ORIGIN(RAM) + LENGTH(RAM);
  _rom_end = LOADADDR(.data) + SIZEOF(.data);
  ASSERT(_stack_top - _ebss >= 512, "BootRam: ngăn xếp của bootloader còn dưới 512 byte")
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.riscv.attributes) }
}
