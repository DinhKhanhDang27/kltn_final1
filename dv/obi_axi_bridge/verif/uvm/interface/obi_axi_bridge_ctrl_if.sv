// File: obi_axi_bridge_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface obi_axi_bridge_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  logic req = 0, gnt, we = 0, rvalid, err;
  logic [31:0] addr = 0, wdata = 0, rdata;
  logic [3:0] be = 0;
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
