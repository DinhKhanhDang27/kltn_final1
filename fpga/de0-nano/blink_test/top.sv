module top (input logic CLOCK_50, output logic [7:0] LED);
  logic [25:0] cnt;
  always_ff @(posedge CLOCK_50) cnt <= cnt + 1'b1;
  assign LED = {8{cnt[25]}};
endmodule
