// =============================================================================
// sysctrl_rstctrl.sv — Bộ điều khiển reset hệ thống: kéo dài xung, nhả đồng bộ
//
// Tham chiếu: docs/ip/sysctrl/sysctrl_spec.md (BLK-SYSCTRL-001), D52, D69, D70, D71.
//
// Đầu vào rst_req_i là yêu cầu reset MỨC đã gộp (wdt | ndmreset | reset mềm), cùng miền clk_i.
// Mọi flop chạy trên rst_por_ni (bất đồng bộ đặt). Quy tắc:
//   - rst_por_ni thấp  : cnt_q = ResetCycles, bộ đồng bộ = 0 ngay lập tức -> rst_sys_no = 0.
//   - cạnh clk_i thấy rst_req_i = 1 (kể cả đang giữ reset hoặc đang nhả): nạp lại cnt_q = ResetCycles,
//     xóa bộ đồng bộ (reset hệ thống hạ xuống một cạnh sau khi nguồn được lấy mẫu).
//   - rst_req_i = 0    : cnt_q đếm lùi về 0, rồi 2 FF đồng bộ nhả: s1 lên ở cạnh kế, s2 (= rst_sys_no) lên
//                        ở cạnh sau nữa. Nguồn đến đúng cạnh s2 sắp lên sẽ ghi đè (s2 không lên, không glitch).
// Độ dài mức thấp của rst_sys_no kể từ cạnh lấy mẫu nguồn cuối cùng = ResetCycles + 2 clock.
// Một xung 1 clock trên nguồn là đủ để kích; nguồn giữ mức cao thì reset kéo dài tới ResetCycles + 2
// clock sau cạnh cuối cùng nguồn còn cao.
// =============================================================================
module sysctrl_rstctrl #(
    parameter int unsigned ResetCycles = 16
) (
    input logic clk_i,
    input logic rst_por_ni,

    // Yêu cầu reset mức, đã gộp các nguồn (không gồm reset nguồn)
    input logic rst_req_i,

    // Reset hệ thống, tích cực mức thấp, nhả đồng bộ với clk_i
    output logic rst_sys_no
);

  if (ResetCycles < 2 || ResetCycles > 255) begin : g_bad_reset_cycles
    $error("sysctrl_rstctrl: ResetCycles must be in 2..255");
  end

  localparam int unsigned CntW = $clog2(ResetCycles + 1);
  localparam logic [CntW-1:0] CntInit = CntW'(ResetCycles);

  logic [CntW-1:0] cnt_q, cnt_d;
  logic sync1_q, sync1_d;
  logic sync2_q, sync2_d;

  always_comb begin
    cnt_d   = cnt_q;
    sync1_d = 1'b0;
    sync2_d = 1'b0;
    if (rst_req_i) begin
      cnt_d = CntInit;
    end else begin
      if (cnt_q != '0) cnt_d = cnt_q - CntW'(1);
      sync1_d = (cnt_q == '0);
      sync2_d = sync1_q;
    end
  end

  always_ff @(posedge clk_i or negedge rst_por_ni) begin
    if (!rst_por_ni) begin
      cnt_q   <= CntInit;
      sync1_q <= 1'b0;
      sync2_q <= 1'b0;
    end else begin
      cnt_q   <= cnt_d;
      sync1_q <= sync1_d;
      sync2_q <= sync2_d;
    end
  end

  assign rst_sys_no = sync2_q;

endmodule
