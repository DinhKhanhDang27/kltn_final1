// File: timer_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của timer.
`include "uvm_macros.svh"
package timer_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "timer_regs_dv.svh"
  `include "timer_config.sv"
  `include "timer_scoreboard.sv"
  `include "timer_coverage.sv"
  `include "timer_env.sv"
  `include "timer_base_seq.sv"
  `include "timer_reg_reset_seq.sv"
  `include "timer_reg_rw_seq.sv"
  `include "timer_reg_access_corner_seq.sv"
  `include "timer_oneshot_seq.sv"
  `include "timer_oneshot_corner_seq.sv"
  `include "timer_periodic_seq.sv"
  `include "timer_periodic_corner_seq.sv"
  `include "timer_prescale_seq.sv"
  `include "timer_prescale_corner_seq.sv"
  `include "timer_mode64_seq.sv"
  `include "timer_mode64_corner_seq.sv"
  `include "timer_wdt_seq.sv"
  `include "timer_wdt_corner_seq.sv"
  `include "timer_pet_corner_seq.sv"
  `include "timer_wdt_lock_seq.sv"
  `include "timer_wdt_lock_corner_seq.sv"
  `include "timer_irq_seq.sv"
  `include "timer_irq_corner_seq.sv"
  `include "timer_random_corner_seq.sv"
  `include "timer_test.sv"
endpackage
