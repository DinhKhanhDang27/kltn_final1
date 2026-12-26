// File: ibex_wrapper_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface ibex_wrapper_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  logic [31:0] boot_addr = 0;
  logic irq_software = 0, irq_timer = 0, debug_req = 0, core_sleep, double_fault;
  logic [14:0] irq_fast = 0;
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
