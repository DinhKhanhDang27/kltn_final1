// File: uart_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của uart.
`include "uvm_macros.svh"
package uart_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "uart_regs_dv.svh"
  `include "uart_config.sv"
  `include "uart_serial_agent.sv"
  `include "uart_scoreboard.sv"
  `include "uart_coverage.sv"
  `include "uart_env.sv"
  `include "uart_base_seq.sv"
  `include "uart_reg_reset_seq.sv"
  `include "uart_reg_rw_seq.sv"
  `include "uart_reg_access_corner_seq.sv"
  `include "uart_tx_seq.sv"
  `include "uart_tx_corner_seq.sv"
  `include "uart_rx_seq.sv"
  `include "uart_rx_corner_seq.sv"
  `include "uart_baud_seq.sv"
  `include "uart_baud_corner_seq.sv"
  `include "uart_loopback_seq.sv"
  `include "uart_loopback_corner_seq.sv"
  `include "uart_fifo_seq.sv"
  `include "uart_fifo_corner_seq.sv"
  `include "uart_watermark_corner_seq.sv"
  `include "uart_irq_seq.sv"
  `include "uart_irq_corner_seq.sv"
  `include "uart_random_corner_seq.sv"
  `include "uart_test.sv"
endpackage
