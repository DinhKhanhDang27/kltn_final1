// File: prim_arb_rr_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface prim_arb_rr_ctrl_if (
    input logic clk
);
  logic        rst_n = 1;
  logic [63:0] req = 0;
  logic        lock = 0;
  logic        ack = 0;
  logic [63:0] gnt;
  logic [ 5:0] idx;
  logic        vld;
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
