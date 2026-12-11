module top (input logic CLOCK_50, output logic [17:0] LEDR);
  logic [25:0] cnt;
  always_ff @(posedge CLOCK_50) cnt <= cnt + 1'b1;
  assign LEDR = {18{cnt[25]}};
endmodule
