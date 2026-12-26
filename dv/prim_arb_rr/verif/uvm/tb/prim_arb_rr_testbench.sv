// File: prim_arb_rr_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench: prim_arb_rr với N cấu hình được, nới gnt/idx về 64/6 bit.
module prim_arb_rr_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import prim_arb_rr_dv_pkg::*;
  parameter int unsigned N = 3;
  localparam int unsigned IdxW = (N > 1) ? $clog2(N) : 1;

  logic clk = 0;
  always #10 clk = ~clk;
  prim_arb_rr_ctrl_if ctrl_intf (clk);
  logic [N-1:0] gnt;
  logic [IdxW-1:0] idx;
  assign ctrl_intf.gnt = 64'(gnt);
  assign ctrl_intf.idx = 6'(idx);

  prim_arb_rr #(
      .N(N)
  ) u_dut (
      .clk_i (clk),
      .rst_ni(ctrl_intf.rst_n),
      .req_i (ctrl_intf.req[N-1:0]),
      .lock_i(ctrl_intf.lock),
      .ack_i (ctrl_intf.ack),
      .gnt_o (gnt),
      .idx_o (idx),
      .vld_o (ctrl_intf.vld)
  );

  initial begin
    prim_arb_rr_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.N        = N;
    uvm_config_db#(prim_arb_rr_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
