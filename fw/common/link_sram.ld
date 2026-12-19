/* link_sram.ld — ứng dụng nạp vào SRAM qua bootloader (UART hoặc JTAG): ảnh ở đầu SRAM,
 * điểm vào _start = SRAM_BASE + 0x80, ngăn xếp ở đỉnh SRAM. Ảnh (mã + dữ liệu khởi tạo) phải nằm trong
 * cửa sổ nạp [SRAM_BASE, BootRam) vì bootloader từ chối ảnh chồng lên BootRam (REQ-BOOT-005, 009).
 * Tác giả: Phạm Chí Đạt. Tiền xử lý bằng cpp. */
#include "soc_map.h"

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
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
  } > RAM

  _sidata = LOADADDR(.data);
  .data : ALIGN(4)
  {
    _sdata = .;
    *(.data .data.*)
    *(.sdata .sdata.*)
    . = ALIGN(4);
    _edata = .;
  } > RAM

  _image_end = .;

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
  ASSERT(_image_end <= BOOTRAM_BASE, "ảnh nạp chồng lên BootRam: bootloader sẽ từ chối")
  ASSERT(_stack_top - . >= 1024, "SRAM: ngăn xếp ứng dụng còn dưới 1 KB")
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) *(.riscv.attributes) }
}
