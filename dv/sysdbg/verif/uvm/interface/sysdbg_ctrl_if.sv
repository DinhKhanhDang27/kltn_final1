// File: sysdbg_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface sysdbg_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  // Quét JTAG
  logic tck = 0, capture = 0, shift = 0, update = 0, tdi = 0, tdo;
  logic [4:0] ir = 1;
  // DMI (chế độ DTM và vjtag)
  logic req_valid, req_ready = 1, resp_valid = 0, resp_ready, dmi_rst_n;
  logic [6:0] req_addr;
  logic [31:0] req_data, resp_data = 0;
  logic [1:0] req_op, resp_resp = 0;
  // Hart và SBA (chế độ có Debug Module)
  logic debug_req, ndmreset, dmactive, ndmreset_ack = 0;
  logic slv_req = 0, slv_we = 0, slv_gnt, slv_rvalid;
  logic [31:0] slv_addr = 0, slv_wdata = 0, slv_rdata;
  logic [3:0] slv_be = 0;
  logic sba_req, sba_we, sba_gnt = 0, sba_rvalid = 0, sba_err = 0;
  logic [31:0] sba_addr, sba_wdata, sba_rdata = 0;
  logic [3:0] sba_be;
  int unsigned tck_ns = 80;  // chu kỳ TCK
  always #(tck_ns * 0.5ns) tck = ~tck;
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
