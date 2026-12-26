// File: dv_lib_pkg.sv
// Tác giả: Phạm Chí Đạt
// Thư viện UVM dùng chung của mọi IP: số ngẫu nhiên theo +SEED, scoreboard gốc đếm số phép kiểm, plusarg chọn sequence.
`include "uvm_macros.svh"
package dv_lib_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;

  // xorshift32 riêng, lặp lại được theo +SEED trên mọi simulator; không dùng randomize() vì xsim 2023.2 không áp constraint.
  int unsigned dv_rng_state = 32'h1234_5678;

  function automatic void dv_seed(int unsigned s);
    dv_rng_state = (s * 32'd2654435761) ^ 32'h9E37_79B9;
    if (dv_rng_state == 0) dv_rng_state = 1;
  endfunction

  function automatic int unsigned rnd();
    dv_rng_state ^= dv_rng_state << 13;
    dv_rng_state ^= dv_rng_state >> 17;
    dv_rng_state ^= dv_rng_state << 5;
    return dv_rng_state;
  endfunction

  function automatic int unsigned rnd_range(int unsigned lo, int unsigned hi);
    return lo + ((rnd() >> 3) % (hi - lo + 1));
  endfunction

  function automatic bit rnd_pct(int unsigned pct);
    return ((rnd() >> 5) % 100) < pct;
  endfunction

  // Tên sequence lấy từ +SEQ_CLASS (hoặc +UVM_TESTCASE); thiếu tên là lỗi cấu hình.
  function automatic string dv_seq_name();
    string s;
    int unsigned seed = 1;
    void'($value$plusargs("SEED=%d", seed));
    dv_seed(seed);
    if ($value$plusargs("SEQ_CLASS=%s", s)) return s;
    if ($value$plusargs("UVM_TESTCASE=%s", s)) return s;
    `uvm_fatal("DV_CFG", "no sequence given: +SEQ_CLASS or +UVM_TESTCASE is required")
    return "";
  endfunction

  // Scoreboard gốc: mọi phép so đi qua chk/chk_eq; không có phép kiểm nào thì test FAIL.
  class dv_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(dv_scoreboard)
    int unsigned n_checks;
    int unsigned n_errors;

    function new(string name = "dv_scoreboard", uvm_component parent = null);
      super.new(name, parent);
    endfunction

    function void chk(bit ok, string msg);
      n_checks++;
      if (!ok) begin
        n_errors++;
        `uvm_error("CHECK", msg)
      end
    endfunction

    function void chk_eq(bit [255:0] act, bit [255:0] exp, string what);
      chk(act === exp, $sformatf("%s: actual 0x%0h, expected 0x%0h", what, act, exp));
    endfunction

    function void report_phase(uvm_phase phase);
      if (n_checks == 0) `uvm_error("CHECK", "no check was executed")
      `uvm_info("DV_RESULT", $sformatf("checks=%0d errors=%0d", n_checks, n_errors), UVM_LOW)
    endfunction
  endclass
endpackage
