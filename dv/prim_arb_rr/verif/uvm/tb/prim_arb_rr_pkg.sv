// File: prim_arb_rr_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của prim_arb_rr.
`include "uvm_macros.svh"
package prim_arb_rr_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  `include "prim_arb_rr_config.sv"
  `include "prim_arb_rr_item.sv"
  `include "prim_arb_rr_agent.sv"
  `include "prim_arb_rr_scoreboard.sv"
  `include "prim_arb_rr_coverage.sv"
  `include "prim_arb_rr_env.sv"
  `include "prim_arb_rr_base_seq.sv"
  `include "prim_arb_rr_reset_seq.sv"
  `include "prim_arb_rr_reset_corner_seq.sv"
  `include "prim_arb_rr_single_seq.sv"
  `include "prim_arb_rr_single_corner_seq.sv"
  `include "prim_arb_rr_fair_seq.sv"
  `include "prim_arb_rr_fair_corner_seq.sv"
  `include "prim_arb_rr_lock_seq.sv"
  `include "prim_arb_rr_lock_corner_seq.sv"
  `include "prim_arb_rr_no_ack_seq.sv"
  `include "prim_arb_rr_random_corner_seq.sv"
  `include "prim_arb_rr_test.sv"
endpackage
