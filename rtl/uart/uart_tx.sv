// =============================================================================
// uart_tx.sv — Bộ phát UART 8N1 (D49)
//
// Tham chiếu: docs/ip/uart/uart_spec.md (BLK-UART-001), REQ-FUNC-001, REQ-FUNC-002.
//
// Thời gian tính bằng tick x16 (tick_x16_i, một xung 1 cycle mỗi 1/16 bit). Mỗi bit dài đúng 16 tick.
// Khung: start (0), 8 bit dữ liệu LSB trước, stop (1). Khung bắt đầu ở một tick; ở tick kết thúc bit stop,
// nếu còn byte thì khung kế bắt đầu ngay (khoảng cách đúng 160 tick, không chèn thêm bit nghỉ).
// en_i chỉ chặn việc BẮT ĐẦU khung mới; khung đang gửi luôn gửi xong.
// =============================================================================
module uart_tx (
    input logic clk_i,
    input logic rst_ni,

    input logic tick_x16_i,  // xung tick x16
    input logic en_i,        // cho phép bắt đầu khung mới

    // Lấy byte từ FIFO TX (first-word-fall-through)
    input  logic       fifo_rvalid_i,
    output logic       fifo_rready_o,
    input  logic [7:0] fifo_rdata_i,

    output logic idle_o,  // không đang gửi khung
    output logic tx_o     // chân phát, mức nghỉ = 1
);

  // Chỉ số bit trong khung: 0 = start, 1..8 = dữ liệu bit 0..7, 9 = stop
  localparam logic [3:0] BitStop = 4'd9;

  logic active_d, active_q;
  logic [3:0] cnt_d, cnt_q;  // đếm tick trong một bit, 0..15
  logic [3:0] bit_d, bit_q;  // chỉ số bit trong khung
  logic [7:0] shreg_d, shreg_q;  // byte đang gửi
  logic line_d, line_q;  // mức chân phát (đăng ký để không có glitch)
  logic start_new;

  assign start_new = en_i && fifo_rvalid_i;

  always_comb begin
    active_d      = active_q;
    cnt_d         = cnt_q;
    bit_d         = bit_q;
    shreg_d       = shreg_q;
    line_d        = line_q;
    fifo_rready_o = 1'b0;

    if (tick_x16_i) begin
      if (!active_q) begin
        if (start_new) begin
          fifo_rready_o = 1'b1;
          shreg_d       = fifo_rdata_i;
          active_d      = 1'b1;
          bit_d         = 4'd0;
          cnt_d         = 4'd0;
          line_d        = 1'b0;
        end
      end else if (cnt_q != 4'd15) begin
        cnt_d = cnt_q + 4'd1;
      end else begin
        cnt_d = 4'd0;
        if (bit_q == BitStop) begin
          // hết bit stop: về nghỉ, hoặc bắt đầu ngay khung kế tiếp
          active_d = 1'b0;
          line_d   = 1'b1;
          if (start_new) begin
            fifo_rready_o = 1'b1;
            shreg_d       = fifo_rdata_i;
            active_d      = 1'b1;
            bit_d         = 4'd0;
            line_d        = 1'b0;
          end
        end else begin
          bit_d  = bit_q + 4'd1;
          // vào bit 1..8: phát bit dữ liệu thứ (bit_d - 1); vào bit 9: phát stop
          line_d = (bit_d == BitStop) ? 1'b1 : shreg_q[bit_q[2:0]];
        end
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      active_q <= 1'b0;
      cnt_q    <= 4'd0;
      bit_q    <= 4'd0;
      shreg_q  <= 8'd0;
      line_q   <= 1'b1;
    end else begin
      active_q <= active_d;
      cnt_q    <= cnt_d;
      bit_q    <= bit_d;
      shreg_q  <= shreg_d;
      line_q   <= line_d;
    end
  end

  assign idle_o = !active_q;
  assign tx_o   = line_q;

endmodule
