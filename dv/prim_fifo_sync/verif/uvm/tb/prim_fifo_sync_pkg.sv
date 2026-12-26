// File: prim_fifo_sync_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của prim_fifo_sync.
`include "uvm_macros.svh"
package prim_fifo_sync_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  `include "prim_fifo_sync_config.sv"
  `include "prim_fifo_sync_item.sv"
  `include "prim_fifo_sync_agent.sv"
  `include "prim_fifo_sync_scoreboard.sv"
  `include "prim_fifo_sync_coverage.sv"
  `include "prim_fifo_sync_env.sv"
  `include "prim_fifo_sync_base_seq.sv"
  `include "prim_fifo_sync_reset_seq.sv"
  `include "prim_fifo_sync_reset_corner_seq.sv"
  `include "prim_fifo_sync_fill_drain_seq.sv"
  `include "prim_fifo_sync_overflow_corner_seq.sv"
  `include "prim_fifo_sync_full_rate_seq.sv"
  `include "prim_fifo_sync_latency_corner_seq.sv"
  `include "prim_fifo_sync_clear_seq.sv"
  `include "prim_fifo_sync_clear_corner_seq.sv"
  `include "prim_fifo_sync_random_corner_seq.sv"
  `include "prim_fifo_sync_test.sv"
endpackage
