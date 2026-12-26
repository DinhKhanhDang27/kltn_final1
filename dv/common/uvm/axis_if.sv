// File: axis_if.sv
// Tác giả: Phạm Chí Đạt
// Chân AXI4-Stream 32 bit (tuser tối đa 300 bit) và assertion: valid/payload giữ ổn định tới ready (ARM IHI 0051).
interface axis_if (
    input logic clk,
    input logic rst_n
);
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  logic tvalid = 0, tready = 0, tlast = 0;
  logic [31:0] tdata = 0;
  logic [3:0] tkeep = 0;
  logic [299:0] tuser = 0;
  bit chk_en = 1;

  a_stable :
  assert property (@(posedge clk) disable iff (!rst_n || !chk_en)
    (tvalid && !tready) |=> (tvalid && $stable(
      {tdata, tkeep, tlast, tuser}
  )))
  else uvm_report_error("AXIS_SVA", "valid or payload changed before ready");
  a_x :
  assert property (@(posedge clk) disable iff (!rst_n) !$isunknown({tvalid, tready}))
  else uvm_report_error("AXIS_SVA", "X on handshake");
endinterface
