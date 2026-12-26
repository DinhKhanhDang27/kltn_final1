// File: sha256_ctrl_if.sv
// Tác giả: Phạm Chí Đạt
// Chân điều khiển ngoài bus của DUT và tác vụ reset.
interface sha256_ctrl_if (
    input logic clk
);
  logic rst_n = 1;
  // kết quả của engine
  logic res_valid, res_ready = 1, busy, proto_err;
  logic [255:0] res_digest;
  int unsigned ready_pct = 100;
  // lõi nén: vào theo block
  logic blk_valid = 0, blk_ready, dg_valid;
  logic [511:0] blk_data = 0;
  logic [  1:0] blk_init = 1;
  logic [255:0] blk_state = 0, dg;

  a_hold :
  assert property (@(posedge clk) disable iff (!rst_n) (res_valid && !res_ready) |=>
    (res_valid && $stable(
      res_digest
  )))
  else uvm_pkg::uvm_report_error("SHA_SVA", "result lost before ready");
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
