// File: ibex_wrapper_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của ibex_wrapper.
`include "uvm_macros.svh"
package ibex_wrapper_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "ibex_wrapper_config.sv"
  `include "ibex_wrapper_asm.sv"
  `include "ibex_wrapper_scoreboard.sv"
  `include "ibex_wrapper_coverage.sv"
  `include "ibex_wrapper_env.sv"
  `include "ibex_wrapper_prog_base_seq.sv"
  `include "ibex_wrapper_base_seq.sv"
  `include "ibex_wrapper_exec_seq.sv"
  `include "ibex_wrapper_exec_corner_seq.sv"
  `include "ibex_wrapper_mem_seq.sv"
  `include "ibex_wrapper_mem_corner_seq.sv"
  `include "ibex_wrapper_irq_seq.sv"
  `include "ibex_wrapper_irq_corner_seq.sv"
  `include "ibex_wrapper_trap_seq.sv"
  `include "ibex_wrapper_trap_corner_seq.sv"
  `include "ibex_wrapper_bus_error_corner_seq.sv"
  `include "ibex_wrapper_boot_corner_seq.sv"
  `include "ibex_wrapper_reset_corner_seq.sv"
  `include "ibex_wrapper_stall_corner_seq.sv"
  `include "ibex_wrapper_sleep_seq.sv"
  `include "ibex_wrapper_debug_corner_seq.sv"
  `include "ibex_wrapper_test.sv"
endpackage
