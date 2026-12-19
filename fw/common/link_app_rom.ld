/* link_app_rom.ld — ứng dụng nhúng trong ROM, chạy tại chỗ (XIP) từ AppOffset + APP_CODE_GAP;
 * .data chép sang SRAM bằng crt0, .bss và ngăn xếp ở SRAM (ngăn xếp ở đỉnh SRAM).
 * Header 16 byte (APP_MAGIC, entry, length, crc32) nằm ở AppOffset và do util/romgen.py thêm vào.
 * Tác giả: Phạm Chí Đạt. Tiền xử lý bằng cpp. */
#include "soc_map.h"

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
  ROM (rx)  : ORIGIN = ROM_BASE + APP_OFFSET + 256, LENGTH = ROM_BYTES - APP_OFFSET - 256
  RAM (rwx) : ORIGIN = SRAM_BASE, LENGTH = SRAM_BYTES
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

  .noinit (NOLOAD) : ALIGN(16)
  {
    *(.noinit .noinit.*)
  } > RAM

  _stack_top = ORIGIN(RAM) + LENGTH(RAM);
  ASSERT(((ROM_BASE + APP_OFFSET) & 0xff) == 0, "AppOffset phải căn 256 byte (mtvec)")
  ASSERT(_stack_top - . >= 1024, "SRAM: ngăn xếp ứng dụng còn dưới 1 KB")
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.riscv.attributes) }
}
