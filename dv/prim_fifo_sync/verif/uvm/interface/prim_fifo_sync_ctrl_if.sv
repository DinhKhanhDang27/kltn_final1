// File: prim_fifo_sync_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface prim_fifo_sync_ctrl_if (
    input logic clk
);
  logic        rst_n = 1;
  logic        clr = 0;
  logic        wvalid = 0;
  logic        wready;
  logic [63:0] wdata = 0;
  logic        rvalid;
  logic        rready = 0;
  logic [63:0] rdata;
  logic [15:0] depth;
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
