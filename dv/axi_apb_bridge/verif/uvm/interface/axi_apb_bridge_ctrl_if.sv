// File: axi_apb_bridge_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface axi_apb_bridge_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  // phía APB: DUT là requester
  apb_pkg::apb_req_t req;
  apb_pkg::apb_rsp_t rsp = '0;

  // ARM IHI 0024: setup một chu kỳ rồi access; payload ổn định tới khi pready
  a_setup :
  assert property (@(posedge clk) disable iff (!rst_n) (req.psel && !req.penable) |=>
    (req.psel && req.penable && $stable(
      {req.paddr, req.pwrite, req.pwdata, req.pstrb, req.pprot}
  )))
  else uvm_pkg::uvm_report_error("APB_SVA", "setup not followed by access");
  a_wait :
  assert property (@(posedge clk) disable iff (!rst_n) (req.penable && !rsp.pready) |=>
    (req.psel && req.penable && $stable(
      {req.paddr, req.pwrite, req.pwdata, req.pstrb, req.pprot}
  )))
  else uvm_pkg::uvm_report_error("APB_SVA", "access changed before pready");
  a_en :
  assert property (@(posedge clk) disable iff (!rst_n) req.penable |-> $past(req.psel))
  else uvm_pkg::uvm_report_error("APB_SVA", "penable without setup");
  // Reset bất đồng bộ, nhả sau cạnh clock; cạnh xuống có thật để flop thấy reset
  task do_reset(int unsigned n = 5);
    rst_n <= 0;
    repeat (n) @(posedge clk);
    rst_n <= 1;
  endtask
  initial begin
    #3 do_reset();
  end
endinterface
