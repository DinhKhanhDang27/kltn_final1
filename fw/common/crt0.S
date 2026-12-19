/* crt0.S — bảng vector, điểm vào reset và khởi tạo C cho Ibex (RV32IMC, mtvec kiểu vectored).
 *
 * Tác giả: Phạm Chí Đạt.
 *
 * Bố cục dùng chung cho bootloader (ROM 0x0), ứng dụng nhúng (ROM, AppOffset + APP_CODE_GAP) và
 * ứng dụng nạp vào SRAM: bảng vector (32 mục x 4 byte) ở đầu ảnh, điểm vào reset `_start` ở +0x80.
 * Ibex nhảy tới BASE + 4*cause khi ngắt và tới BASE khi ngoại lệ; BASE phải căn 256 byte.
 * Reset của Ibex vào boot_addr + 0x80, nên bootloader nằm với bảng vector ở 0x0 (BLK-BOOT-001 REQ-BOOT-001).
 * Ứng dụng đặt lại mtvec về bảng của riêng nó (mtvec ghi được ở Ibex small).
 *
 * Trình xử lý ngắt: định nghĩa một hàm C có tên isr_msoft, isr_mtimer, isr_mext, isr_fast0 ... isr_fast14
 * (dùng __attribute__((interrupt))) để thay mục mặc định.
 */
  .section .vectors, "ax", @progbits
  .option push
  .option norvc
  .option norelax
  .global _vectors
_vectors:
  j _exc_entry        /* 0: ngoại lệ */
  j _default_isr      /* 1 */
  j _default_isr      /* 2 */
  j isr_msoft         /* 3: ngắt phần mềm */
  j _default_isr      /* 4 */
  j _default_isr      /* 5 */
  j _default_isr      /* 6 */
  j isr_mtimer        /* 7: ngắt timer */
  j _default_isr      /* 8 */
  j _default_isr      /* 9 */
  j _default_isr      /* 10 */
  j isr_mext          /* 11: ngắt ngoài */
  j _default_isr      /* 12 */
  j _default_isr      /* 13 */
  j _default_isr      /* 14 */
  j _default_isr      /* 15 */
  j isr_fast0         /* 16: ngắt nhanh 0 ... */
  j isr_fast1
  j isr_fast2
  j isr_fast3
  j isr_fast4
  j isr_fast5
  j isr_fast6
  j isr_fast7
  j isr_fast8
  j isr_fast9
  j isr_fast10
  j isr_fast11
  j isr_fast12
  j isr_fast13
  j isr_fast14        /* 30 */
  j _default_isr      /* 31 */
  .option pop

  .macro weak_isr name
  .weak \name
  .set \name, _default_isr
  .endm
  weak_isr isr_msoft
  weak_isr isr_mtimer
  weak_isr isr_mext
  weak_isr isr_fast0
  weak_isr isr_fast1
  weak_isr isr_fast2
  weak_isr isr_fast3
  weak_isr isr_fast4
  weak_isr isr_fast5
  weak_isr isr_fast6
  weak_isr isr_fast7
  weak_isr isr_fast8
  weak_isr isr_fast9
  weak_isr isr_fast10
  weak_isr isr_fast11
  weak_isr isr_fast12
  weak_isr isr_fast13
  weak_isr isr_fast14

  .section .text.reset, "ax", @progbits
  .global _start
_start:
  la sp, _stack_top
  csrci mstatus, 0x8              /* tắt ngắt toàn cục */
  csrw mie, zero
  la t0, _vectors
  ori t0, t0, 1                   /* chế độ vectored (Ibex tự ép) */
  csrw mtvec, t0
  csrw mcountinhibit, zero        /* mcycle chạy: delay và đo thời gian dựa vào nó */

  la a0, _sidata                  /* chép .data từ ảnh sang RAM (bỏ qua nếu cùng địa chỉ) */
  la a1, _sdata
  la a2, _edata
  beq a0, a1, 2f
1:
  bgeu a1, a2, 2f
  lw t0, 0(a0)
  sw t0, 0(a1)
  addi a0, a0, 4
  addi a1, a1, 4
  j 1b
2:
  la a0, _sbss                    /* xóa .bss */
  la a1, _ebss
3:
  bgeu a0, a1, 4f
  sw zero, 0(a0)
  addi a0, a0, 4
  j 3b
4:
  call main
_halt:
  wfi
  j _halt

  .section .text.trap, "ax", @progbits
  .weak _exc_entry
  .global _default_isr
_default_isr:
_exc_entry:
  csrr a0, mcause
  csrr a1, mepc
  csrr a2, mtval
  call fw_exception               /* không trở về */
  j _halt
