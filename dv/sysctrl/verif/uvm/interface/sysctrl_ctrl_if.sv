// File: sysctrl_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface sysctrl_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  // rst_n là reset nguồn (rst_por_ni)
  logic wdt = 0;
  logic ndm = 0;
  logic pll = 0;
  logic boot = 0;
  logic rst_sys_n;
  logic rst_cpu_n;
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
