// File: sha256_pkg.sv
// Tác giả: Phạm Chí Đạt
// Package UVM của sha256.
`include "uvm_macros.svh"
package sha256_dv_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  import axis_vip_pkg::*;
  import sha256_ref_pkg::*;
  import nist_vec_pkg::nist_vec;
  import nist_vec_pkg::load_rsp;
  `include "sha256_config.sv"
  `include "sha256_scoreboard.sv"
  `include "sha256_coverage.sv"
  `include "sha256_env.sv"
  `include "sha256_msg_base_seq.sv"
  `include "sha256_base_seq.sv"
  `include "sha256_core_seq.sv"
  `include "sha256_core_corner_seq.sv"
  `include "sha256_nist_seq.sv"
  `include "sha256_nist_corner_seq.sv"
  `include "sha256_monte_corner_seq.sv"
  `include "sha256_length_corner_seq.sv"
  `include "sha256_hmac_seq.sv"
  `include "sha256_hmac_corner_seq.sv"
  `include "sha256_raw_seq.sv"
  `include "sha256_raw_corner_seq.sv"
  `include "sha256_proto_corner_seq.sv"
  `include "sha256_stall_corner_seq.sv"
  `include "sha256_random_corner_seq.sv"
  `include "sha256_perf_seq.sv"
  `include "sha256_reset_corner_seq.sv"
  `include "sha256_test.sv"
endpackage
