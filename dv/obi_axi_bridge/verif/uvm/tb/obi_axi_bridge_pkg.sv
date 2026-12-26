// File: obi_axi_bridge_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của obi_axi_bridge.
`include "uvm_macros.svh"
package obi_axi_bridge_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "obi_axi_bridge_config.sv"
  `include "obi_driver.sv"
  `include "obi_axi_bridge_scoreboard.sv"
  `include "obi_axi_bridge_coverage.sv"
  `include "obi_axi_bridge_env.sv"
  `include "obi_axi_bridge_base_seq.sv"
  `include "obi_axi_bridge_single_seq.sv"
  `include "obi_axi_bridge_single_corner_seq.sv"
  `include "obi_axi_bridge_error_seq.sv"
  `include "obi_axi_bridge_error_corner_seq.sv"
  `include "obi_axi_bridge_stall_corner_seq.sv"
  `include "obi_axi_bridge_reset_corner_seq.sv"
  `include "obi_axi_bridge_test.sv"
endpackage
