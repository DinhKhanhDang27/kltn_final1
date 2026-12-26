// File: sysctrl_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của sysctrl.
`include "uvm_macros.svh"
package sysctrl_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "sysctrl_regs_dv.svh"
  `include "sysctrl_config.sv"
  `include "sysctrl_scoreboard.sv"
  `include "sysctrl_coverage.sv"
  `include "sysctrl_env.sv"
  `include "sysctrl_base_seq.sv"
  `include "sysctrl_reg_reset_seq.sv"
  `include "sysctrl_reg_rw_seq.sv"
  `include "sysctrl_reg_access_corner_seq.sv"
  `include "sysctrl_id_seq.sv"
  `include "sysctrl_boot_pins_seq.sv"
  `include "sysctrl_boot_pins_corner_seq.sv"
  `include "sysctrl_hw_reset_seq.sv"
  `include "sysctrl_hw_reset_corner_seq.sv"
  `include "sysctrl_soft_reset_seq.sv"
  `include "sysctrl_soft_reset_corner_seq.sv"
  `include "sysctrl_cause_corner_seq.sv"
  `include "sysctrl_scratch_seq.sv"
  `include "sysctrl_cpu_hold_seq.sv"
  `include "sysctrl_cpu_hold_corner_seq.sv"
  `include "sysctrl_random_corner_seq.sv"
  `include "sysctrl_test.sv"
endpackage
