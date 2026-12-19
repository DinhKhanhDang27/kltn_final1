// =============================================================================
// gpio_filter.sv — Đồng bộ 2 FF và lọc nảy theo từng chân vào
//
// Tham chiếu: gpio_spec.md (BLK-GPIO-001), D50, D63. Cùng ý tưởng với prim_filter_ctr của OpenTitan
// (docs/references/opensource/opentitan_gpio), nhưng ngưỡng là thanh ghi FILTER_CYCLES (20 bit)
// và quy tắc chấp nhận được định nghĩa lại bằng mô hình Python độc lập (dv/gpio_model.py).
//
// Mỗi chân i:
//   sync1_q → sync2_q: hai flop đồng bộ hóa (gpio_in_i không đồng bộ với clk_i).
//   filter_en_i[i] = 0: val_o[i] = sync2_q[i]; bộ lọc bám theo sync2_q (acc = sync2, cnt = 0) để
//                       bật lọc giữa chừng không tạo sườn giả.
//   filter_en_i[i] = 1: acc_q[i] là giá trị đã chấp nhận. sync2_q[i] khác acc_q[i] liên tiếp N cycle
//                       (N = cycles_i) thì acc_q[i] <= sync2_q[i]. Giá trị trở về bằng acc_q ở giữa chừng
//                       thì đếm lại từ 0. Xung có độ dài M cycle (đã đồng bộ) được chấp nhận khi M >= N;
//                       N = 0 hoặc 1: chấp nhận ngay ở cycle đầu tiên khác biệt. val_o[i] = acc_q[i].
// Reset: mọi flop về 0.
// =============================================================================
module gpio_filter #(
    parameter int unsigned Width = 32,
    parameter int unsigned CntWidth = 20
) (
    input logic clk_i,
    input logic rst_ni,

    input logic [Width-1:0] pin_i,
    input logic [Width-1:0] filter_en_i,
    input logic [CntWidth-1:0] cycles_i,

    output logic [Width-1:0] val_o
);

  logic [Width-1:0] sync1_q, sync2_q, acc_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      sync1_q <= '0;
      sync2_q <= '0;
    end else begin
      sync1_q <= pin_i;
      sync2_q <= sync1_q;
    end
  end

  for (genvar i = 0; i < Width; i++) begin : g_bit
    logic [CntWidth-1:0] cnt_q;
    logic diff, accept;
    logic [CntWidth:0] cnt_next;

    assign diff     = sync2_q[i] != acc_q[i];
    assign cnt_next = {1'b0, cnt_q} + {{CntWidth{1'b0}}, 1'b1};
    assign accept   = diff && (cnt_next >= {1'b0, cycles_i});

    always_ff @(posedge clk_i or negedge rst_ni) begin
      if (!rst_ni) begin
        acc_q[i] <= 1'b0;
        cnt_q    <= '0;
      end else if (!filter_en_i[i]) begin
        acc_q[i] <= sync2_q[i];
        cnt_q    <= '0;
      end else if (accept) begin
        acc_q[i] <= sync2_q[i];
        cnt_q    <= '0;
      end else if (diff) begin
        cnt_q <= cnt_next[CntWidth-1:0];
      end else begin
        cnt_q <= '0;
      end
    end

    assign val_o[i] = filter_en_i[i] ? acc_q[i] : sync2_q[i];
  end

endmodule
