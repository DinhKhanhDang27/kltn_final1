// =============================================================================
// timer_chan.sv — Một kênh timer 32 bit (one-shot / chu kỳ)
//
// Tham chiếu: docs/ip/timer/timer_spec.md (BLK-TIMER-001), D51, D66.
// Trên mỗi tick (tick_i) khi en_i = 1 và chưa done: nxt = count + 1;
//   nxt >= cmp  -> phát hit_o (xung 1 cycle); periodic: count = 0; one-shot: count = nxt, done = 1
//   ngược lại   -> count = nxt.
// en_i = 0: count = 0, done = 0 (dừng và nạp lại).
// =============================================================================
module timer_chan (
    input  logic        clk_i,
    input  logic        rst_ni,
    input  logic        tick_i,
    input  logic        en_i,
    input  logic        periodic_i,
    input  logic [31:0] cmp_i,
    output logic [31:0] count_o,
    output logic        done_o,
    output logic        hit_o
);

  logic [31:0] count_q, count_d;
  logic done_q, done_d;
  logic [31:0] nxt;
  logic reached;

  assign nxt = count_q + 32'd1;
  assign reached = (nxt >= cmp_i);
  assign hit_o = en_i & tick_i & ~done_q & reached;

  always_comb begin
    count_d = count_q;
    done_d  = done_q;
    if (!en_i) begin
      count_d = '0;
      done_d  = 1'b0;
    end else if (tick_i && !done_q) begin
      if (reached && periodic_i) begin
        count_d = '0;
      end else begin
        count_d = nxt;
        if (reached) done_d = 1'b1;
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      count_q <= '0;
      done_q  <= 1'b0;
    end else begin
      count_q <= count_d;
      done_q  <= done_d;
    end
  end

  assign count_o = count_q;
  assign done_o  = done_q;

endmodule
