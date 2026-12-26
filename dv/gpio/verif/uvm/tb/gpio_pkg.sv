// File: gpio_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của gpio.
`include "uvm_macros.svh"
package gpio_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "gpio_regs_dv.svh"
  `include "gpio_config.sv"
  `include "gpio_scoreboard.sv"
  `include "gpio_coverage.sv"
  `include "gpio_env.sv"
  `include "gpio_base_seq.sv"
  `include "gpio_reg_reset_seq.sv"
  `include "gpio_reg_rw_seq.sv"
  `include "gpio_reg_access_corner_seq.sv"
  `include "gpio_output_seq.sv"
  `include "gpio_output_corner_seq.sv"
  `include "gpio_input_seq.sv"
  `include "gpio_input_corner_seq.sv"
  `include "gpio_edge_irq_seq.sv"
  `include "gpio_edge_irq_corner_seq.sv"
  `include "gpio_filter_seq.sv"
  `include "gpio_filter_corner_seq.sv"
  `include "gpio_random_corner_seq.sv"
  `include "gpio_test.sv"
endpackage
