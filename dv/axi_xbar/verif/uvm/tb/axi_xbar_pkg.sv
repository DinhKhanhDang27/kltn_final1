// File: axi_xbar_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của axi_xbar.
`include "uvm_macros.svh"
package axi_xbar_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "axi_xbar_config.sv"
  `include "axi_xbar_tracker.sv"
  `include "axi_xbar_scoreboard.sv"
  `include "axi_xbar_coverage.sv"
  `include "axi_xbar_env.sv"
  `include "axi_xbar_base_seq.sv"
  `include "axi_xbar_decode_seq.sv"
  `include "axi_xbar_decode_corner_seq.sv"
  `include "axi_xbar_single_seq.sv"
  `include "axi_xbar_burst_seq.sv"
  `include "axi_xbar_burst_corner_seq.sv"
  `include "axi_xbar_fair_corner_seq.sv"
  `include "axi_xbar_outstanding_corner_seq.sv"
  `include "axi_xbar_parallel_seq.sv"
  `include "axi_xbar_parallel_corner_seq.sv"
  `include "axi_xbar_random_corner_seq.sv"
  `include "axi_xbar_reset_corner_seq.sv"
  `include "axi_xbar_test.sv"
endpackage
