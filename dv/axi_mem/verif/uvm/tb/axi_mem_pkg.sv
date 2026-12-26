// File: axi_mem_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của axi_mem.
`include "uvm_macros.svh"
package axi_mem_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "axi_mem_config.sv"
  `include "axi_mem_scoreboard.sv"
  `include "axi_mem_coverage.sv"
  `include "axi_mem_env.sv"
  `include "axi_mem_base_seq.sv"
  `include "axi_mem_single_seq.sv"
  `include "axi_mem_single_corner_seq.sv"
  `include "axi_mem_burst_seq.sv"
  `include "axi_mem_burst_corner_seq.sv"
  `include "axi_mem_unsupported_corner_seq.sv"
  `include "axi_mem_perf_seq.sv"
  `include "axi_mem_parallel_corner_seq.sv"
  `include "axi_mem_stall_corner_seq.sv"
  `include "axi_mem_reset_corner_seq.sv"
  `include "axi_mem_random_corner_seq.sv"
  `include "axi_mem_init_seq.sv"
  `include "axi_mem_init_corner_seq.sv"
  `include "axi_mem_test.sv"
endpackage
