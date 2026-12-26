// File: timer_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface timer_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  logic pause = 0;
  logic wdt_rst;
  logic irq;
  logic irq_timer;
  logic [63:0] dep_val;
  event dep;
  // Đặt COUNT64 để tới gần biên 32 bit (không thể chờ 2^32 clock); mô hình đặt cùng giá trị
  task deposit(logic [63:0] v);
    @(negedge clk);
    dep_val = v;
    ->dep;
  endtask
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
