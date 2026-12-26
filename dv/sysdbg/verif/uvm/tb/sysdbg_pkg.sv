// File: sysdbg_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của sysdbg.
`include "uvm_macros.svh"
package sysdbg_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  `include "sysdbg_config.sv"
  `include "sysdbg_scoreboard.sv"
  `include "sysdbg_jtag_driver.sv"
  `include "sysdbg_dm_model.sv"
  `include "sysdbg_hart_model.sv"
  `include "sysdbg_sba_model.sv"
  `include "sysdbg_coverage.sv"
  `include "sysdbg_env.sv"
  `include "sysdbg_base_seq.sv"
  `include "sysdbg_dm_base_seq.sv"
  `include "sysdbg_dtm_reg_seq.sv"
  `include "sysdbg_dtm_reg_corner_seq.sv"
  `include "sysdbg_dmi_seq.sv"
  `include "sysdbg_busy_corner_seq.sv"
  `include "sysdbg_error_corner_seq.sv"
  `include "sysdbg_hardreset_corner_seq.sv"
  `include "sysdbg_reset_corner_seq.sv"
  `include "sysdbg_random_corner_seq.sv"
  `include "sysdbg_tck_corner_seq.sv"
  `include "sysdbg_vjtag_seq.sv"
  `include "sysdbg_dm_status_seq.sv"
  `include "sysdbg_ndmreset_corner_seq.sv"
  `include "sysdbg_abstract_seq.sv"
  `include "sysdbg_abstract_corner_seq.sv"
  `include "sysdbg_slave_port_seq.sv"
  `include "sysdbg_sba_seq.sv"
  `include "sysdbg_sba_corner_seq.sv"
  `include "sysdbg_sba_error_corner_seq.sv"
  `include "sysdbg_test.sv"
endpackage
