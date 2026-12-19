// =============================================================================
// timer_count64.sv — Bộ đếm tự do 64 bit và so sánh mức (chế độ 64 bit của TIMER, D91)
//
// Tham chiếu: timer_spec.md (BLK-TIMER-001). Giống mtime/mtimecmp của RISC-V: count_o tăng 1 mỗi tick khi en_i = 1,
// en_i = 0 xóa về 0. level_o = en_i và count_o >= cmp_i, giữ mức (không có one-shot hay chu kỳ).
// =============================================================================
module timer_count64 (
    input  logic        clk_i,
    input  logic        rst_ni,
    input  logic        tick_i,
    input  logic        en_i,
    input  logic [63:0] cmp_i,
    output logic [63:0] count_o,
    output logic        level_o
);

  logic [63:0] count_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) count_q <= '0;
    else if (!en_i) count_q <= '0;
    else if (tick_i) count_q <= count_q + 64'd1;
  end

  assign count_o = count_q;
  assign level_o = en_i && (count_q >= cmp_i);

endmodule
