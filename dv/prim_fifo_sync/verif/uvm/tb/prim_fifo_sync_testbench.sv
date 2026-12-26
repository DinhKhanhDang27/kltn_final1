// File: prim_fifo_sync_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench: prim_fifo_sync, dữ liệu nới về 64 bit.
module prim_fifo_sync_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import prim_fifo_sync_dv_pkg::*;
  parameter int unsigned Width = 32;
  parameter int unsigned Depth = 16;

  logic clk = 0;
  always #10 clk = ~clk;
  prim_fifo_sync_ctrl_if ctrl_intf (clk);
  logic [Width-1:0] rdata;
  logic [$clog2(Depth):0] depth;
  assign ctrl_intf.rdata = 64'(rdata);
  assign ctrl_intf.depth = 16'(depth);

  prim_fifo_sync #(
      .Width(Width),
      .Depth(Depth)
  ) u_dut (
      .clk_i   (clk),
      .rst_ni  (ctrl_intf.rst_n),
      .clr_i   (ctrl_intf.clr),
      .wvalid_i(ctrl_intf.wvalid),
      .wready_o(ctrl_intf.wready),
      .wdata_i (ctrl_intf.wdata[Width-1:0]),
      .rvalid_o(ctrl_intf.rvalid),
      .rready_i(ctrl_intf.rready),
      .rdata_o (rdata),
      .depth_o (depth)
  );

  initial begin
    prim_fifo_sync_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.Width    = Width;
    cfg.Depth    = Depth;
    uvm_config_db#(prim_fifo_sync_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
