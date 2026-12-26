// File: dmi_axi_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của dmi_axi.
`include "uvm_macros.svh"
package dmi_axi_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  `include "dmi_axi_config.sv"
  `include "dmi_driver.sv"
  `include "dmi_axi_scoreboard.sv"
  `include "dmi_axi_coverage.sv"
  `include "dmi_axi_env.sv"
  `include "dmi_axi_base_seq.sv"
  `include "dmi_axi_reg_seq.sv"
  `include "dmi_axi_reg_corner_seq.sv"
  `include "dmi_axi_ndmreset_seq.sv"
  `include "dmi_axi_sba_seq.sv"
  `include "dmi_axi_sba_corner_seq.sv"
  `include "dmi_axi_error_seq.sv"
  `include "dmi_axi_error_corner_seq.sv"
  `include "dmi_axi_sys_reset_corner_seq.sv"
  `include "dmi_axi_random_corner_seq.sv"
  `include "dmi_axi_test.sv"
endpackage
