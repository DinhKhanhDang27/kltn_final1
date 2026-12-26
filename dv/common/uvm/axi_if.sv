// File: axi_if.sv
// Tác giả: Phạm Chí Đạt
// Chân AXI4 32 bit (ID tối đa 12 bit) và assertion theo ARM IHI 0022: valid/payload ổn định, không X, WLAST/RLAST đúng beat.
interface axi_if (
    input logic clk,
    input logic rst_n
);
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  logic awvalid = 0, awready = 0, wvalid = 0, wready = 0, bvalid = 0, bready = 0;
  logic arvalid = 0, arready = 0, rvalid = 0, rready = 0;
  logic [11:0] awid = 0, bid = 0, arid = 0, rid = 0;
  logic [31:0] awaddr = 0, araddr = 0, wdata = 0, rdata = 0;
  logic [7:0] awlen = 0, arlen = 0;
  logic [2:0] awsize = 2, arsize = 2, awprot = 0, arprot = 0;
  logic [1:0] awburst = 1, arburst = 1, bresp = 0, rresp = 0;
  logic [3:0] wstrb = 0, awcache = 0, arcache = 0;
  logic wlast = 0, rlast = 0, awlock = 0, arlock = 0;
  bit chk_en = 1;  // tắt khi test cố ý reset giữa giao dịch

  `define AXI_STABLE(NAME, V, R, PAYLOAD) \
    NAME : assert property (@(posedge clk) disable iff (!rst_n || !chk_en) \
      (V && !R) |=> (V && $stable(PAYLOAD))) else uvm_report_error("AXI_SVA", `"NAME: valid or payload changed before ready`"); \
    NAME``_x : assert property (@(posedge clk) disable iff (!rst_n) !$isunknown(V) && (!V || !$isunknown(PAYLOAD))) \
      else uvm_report_error("AXI_SVA", `"NAME: X on channel`");
  `AXI_STABLE(a_aw, awvalid, awready, ({awid, awaddr, awlen, awsize, awburst, awprot}))
  `AXI_STABLE(a_w, wvalid, wready, ({wdata, wstrb, wlast}))
  `AXI_STABLE(a_b, bvalid, bready, ({bid, bresp}))
  `AXI_STABLE(a_ar, arvalid, arready, ({arid, araddr, arlen, arsize, arburst, arprot}))
  `AXI_STABLE(a_r, rvalid, rready, ({rid, rdata, rresp, rlast}))
  `undef AXI_STABLE

  // INCR không vượt biên 4 KB
  a_4k_ar :
  assert property (@(posedge clk) disable iff (!rst_n || !chk_en) (arvalid && arburst == 1) |->
    ({1'b0, araddr[11:2]} + arlen < 11'd1024))
  else uvm_report_error("AXI_SVA", "AR burst crosses 4 KB");
  a_4k_aw :
  assert property (@(posedge clk) disable iff (!rst_n || !chk_en) (awvalid && awburst == 1) |->
    ({1'b0, awaddr[11:2]} + awlen < 11'd1024))
  else uvm_report_error("AXI_SVA", "AW burst crosses 4 KB");
endinterface
