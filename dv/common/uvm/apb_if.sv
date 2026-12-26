// File: apb_if.sv
// Tác giả: Phạm Chí Đạt
// Chân APB4 và assertion giao thức (ARM IHI 0024E): SETUP rồi ACCESS, tín hiệu giữ ổn định tới PREADY.
interface apb_if (
    input logic clk,
    input logic rst_n
);
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  logic        psel = 0;
  logic        penable = 0;
  logic        pwrite = 0;
  logic [31:0] paddr = 0;
  logic [31:0] pwdata = 0;
  logic [ 3:0] pstrb = 0;
  logic [ 2:0] pprot = 0;
  logic        pready;
  logic [31:0] prdata;
  logic        pslverr;

  property p_setup_access;
    @(posedge clk) disable iff (!rst_n) (psel && !penable) |=> (psel && penable);
  endproperty
  property p_hold;
    @(posedge clk) disable iff (!rst_n) (psel && penable && !pready) |=>
      (psel && penable && $stable(
        paddr
    ) && $stable(
        pwrite
    ) && $stable(
        pwdata
    ) && $stable(
        pstrb
    ));
  endproperty
  property p_known;
    @(posedge clk) disable iff (!rst_n) (psel && penable) |-> !$isunknown(
        pready
    );
  endproperty
  property p_rdata_known;
    @(posedge clk) disable iff (!rst_n) (psel && penable && pready) |-> !$isunknown(
        {pslverr, prdata}
    );
  endproperty
  property p_read_strb;
    @(posedge clk) disable iff (!rst_n) (psel && !pwrite) |-> (pstrb == 0);
  endproperty
  a_setup :
  assert property (p_setup_access)
  else uvm_report_error("APB_SVA", "SETUP not followed by ACCESS");
  a_hold :
  assert property (p_hold)
  else uvm_report_error("APB_SVA", "APB signals changed before PREADY");
  a_known :
  assert property (p_known)
  else uvm_report_error("APB_SVA", "PREADY is X");
  a_rdata :
  assert property (p_rdata_known)
  else uvm_report_error("APB_SVA", "PRDATA or PSLVERR is X");
  a_strb :
  assert property (p_read_strb)
  else uvm_report_error("APB_SVA", "PSTRB must be 0 on read");
endinterface
