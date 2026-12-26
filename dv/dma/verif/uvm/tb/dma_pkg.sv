// File: dma_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của dma.
`include "uvm_macros.svh"
package dma_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axi_vip_pkg::*;
  import axis_vip_pkg::*;
  import apb_vip_pkg::*;
  `include "dma_regs_dv.svh"
  `include "dma_config.sv"
  `include "dma_scoreboard.sv"
  `include "dma_coverage.sv"
  `include "dma_env.sv"
  `include "dma_base_seq.sv"
  `include "dma_reg_seq.sv"
  `include "dma_reg_corner_seq.sv"
  `include "dma_xfer_seq.sv"
  `include "dma_xfer_corner_seq.sv"
  `include "dma_burst_corner_seq.sv"
  `include "dma_len_corner_seq.sv"
  `include "dma_error_corner_seq.sv"
  `include "dma_busy_corner_seq.sv"
  `include "dma_irq_seq.sv"
  `include "dma_stall_corner_seq.sv"
  `include "dma_reset_corner_seq.sv"
  `include "dma_cluster_seq.sv"
  `include "dma_cluster_corner_seq.sv"
  `include "dma_test.sv"
endpackage
