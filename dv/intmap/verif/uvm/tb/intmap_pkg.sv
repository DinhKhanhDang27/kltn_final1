// File: intmap_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của intmap.
`include "uvm_macros.svh"
package intmap_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "intmap_regs_dv.svh"
  `include "intmap_config.sv"
  `include "intmap_scoreboard.sv"
  `include "intmap_coverage.sv"
  `include "intmap_env.sv"
  `include "intmap_base_seq.sv"
  `include "intmap_reg_reset_seq.sv"
  `include "intmap_reg_rw_seq.sv"
  `include "intmap_reg_access_corner_seq.sv"
  `include "intmap_map_seq.sv"
  `include "intmap_map_corner_seq.sv"
  `include "intmap_sw_irq_seq.sv"
  `include "intmap_sw_irq_corner_seq.sv"
  `include "intmap_random_corner_seq.sv"
  `include "intmap_test.sv"
endpackage
