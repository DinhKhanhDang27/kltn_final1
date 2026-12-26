// File: dmi_axi_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface dmi_axi_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  logic rst_sys_n = 1;
  logic req_valid = 0, req_ready, resp_valid, resp_ready = 0, ndmreset;
  logic [6:0] req_addr = 0;
  logic [31:0] req_data = 0, resp_data;
  logic [1:0] req_op = 0, resp_resp;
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
