// File: axi_apb_bridge_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của axi_apb_bridge.
`include "uvm_macros.svh"
package axi_apb_bridge_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "axi_apb_bridge_config.sv"
  `include "apb_responder.sv"
  `include "axi_apb_bridge_scoreboard.sv"
  `include "axi_apb_bridge_coverage.sv"
  `include "axi_apb_bridge_env.sv"
  `include "axi_apb_bridge_base_seq.sv"
  `include "axi_apb_bridge_single_seq.sv"
  `include "axi_apb_bridge_single_corner_seq.sv"
  `include "axi_apb_bridge_error_seq.sv"
  `include "axi_apb_bridge_error_corner_seq.sv"
  `include "axi_apb_bridge_burst_corner_seq.sv"
  `include "axi_apb_bridge_arbitration_corner_seq.sv"
  `include "axi_apb_bridge_random_corner_seq.sv"
  `include "axi_apb_bridge_test.sv"
endpackage
