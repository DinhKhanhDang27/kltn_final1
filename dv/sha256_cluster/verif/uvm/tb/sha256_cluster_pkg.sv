// File: sha256_cluster_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của sha256_cluster.
`include "uvm_macros.svh"
package sha256_cluster_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import apb_vip_pkg::*;
  `include "sha256_cluster_regs_dv.svh"
  import axis_vip_pkg::*;
  import sha256_ref_pkg::*;
  import nist_vec_pkg::nist_vec;
  import nist_vec_pkg::load_rsp;
  `include "sha256_cluster_config.sv"
  `include "sha256_cluster_scoreboard.sv"
  `include "sha256_cluster_coverage.sv"
  `include "sha256_cluster_env.sv"
  `include "sha256_cluster_msg_base_seq.sv"
  `include "sha256_cluster_base_seq.sv"
  `include "sha256_cluster_reg_reset_seq.sv"
  `include "sha256_cluster_reg_rw_seq.sv"
  `include "sha256_cluster_reg_access_corner_seq.sv"
  `include "sha256_cluster_file_seq.sv"
  `include "sha256_cluster_file_corner_seq.sv"
  `include "sha256_cluster_nist_corner_seq.sv"
  `include "sha256_cluster_video_seq.sv"
  `include "sha256_cluster_video_corner_seq.sv"
  `include "sha256_cluster_hmac_seq.sv"
  `include "sha256_cluster_hmac_corner_seq.sv"
  `include "sha256_cluster_key_corner_seq.sv"
  `include "sha256_cluster_key_reload_corner_seq.sv"
  `include "sha256_cluster_cpu_seq.sv"
  `include "sha256_cluster_cpu_corner_seq.sv"
  `include "sha256_cluster_error_corner_seq.sv"
  `include "sha256_cluster_enable_corner_seq.sv"
  `include "sha256_cluster_irq_seq.sv"
  `include "sha256_cluster_irq_corner_seq.sv"
  `include "sha256_cluster_stall_corner_seq.sv"
  `include "sha256_cluster_soft_rst_corner_seq.sv"
  `include "sha256_cluster_counter_seq.sv"
  `include "sha256_cluster_perf_seq.sv"
  `include "sha256_cluster_test.sv"
endpackage
