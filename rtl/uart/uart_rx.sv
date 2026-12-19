// =============================================================================
// uart_rx.sv — Bộ thu UART 8N1 (D49)
//
// Tham chiếu: docs/ip/uart/uart_spec.md (BLK-UART-001), REQ-FUNC-003 … REQ-FUNC-006.
//
// Đầu vào rx_i bất đồng bộ đi qua bộ đồng bộ 2 FF (sync1/sync2) và một FF trễ (sync3) để bắt sườn xuống.
// Thời gian tính bằng tick x16. Bắt đầu khung khi thấy sườn xuống (sync3 = 1, sync2 = 0) lúc rảnh; sau 8
// tick kiểm lại start bit còn thấp (lọc nhiễu hẹp), rồi lấy mẫu mỗi 16 tick: 8 bit dữ liệu LSB trước và
// bit stop (mỗi mẫu ở giữa bit). Stop = 1: đẩy byte (wvalid_o); stop = 0: báo frame_err_o, bỏ byte.
// Sau khung lỗi, bộ thu chỉ nhận khung mới khi đường đã lên mức 1 rồi xuống lại (một "break" dài chỉ
// sinh một lỗi).
// =============================================================================
module uart_rx (
    input logic clk_i,
    input logic rst_ni,

    input logic tick_x16_i,  // xung tick x16
    input logic en_i,        // cho phép thu; về 0 thì bỏ khung đang thu
    input logic rx_i,        // đường thu, bất đồng bộ

    output logic       wvalid_o,     // xung 1 cycle: có byte thu đúng
    output logic [7:0] wdata_o,
    output logic       frame_err_o,  // xung 1 cycle: bit stop = 0
    output logic       idle_o        // không đang thu khung
);

  typedef enum logic [1:0] {
    StIdle,
    StStart,
    StData,
    StStop
  } rx_state_e;

  rx_state_e state_d, state_q;
  logic [3:0] cnt_d, cnt_q;  // đếm tick
  logic [2:0] bit_d, bit_q;  // chỉ số bit dữ liệu
  logic [7:0] shreg_d, shreg_q;
  logic sync1_q, sync2_q, sync3_q;

  // Bộ đồng bộ 2 FF; reset về 1 (mức nghỉ) để không sinh sườn xuống giả sau reset
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      sync1_q <= 1'b1;
      sync2_q <= 1'b1;
      sync3_q <= 1'b1;
    end else begin
      sync1_q <= rx_i;
      sync2_q <= sync1_q;
      sync3_q <= sync2_q;
    end
  end

  logic falling;
  assign falling = sync3_q && !sync2_q;

  always_comb begin
    state_d     = state_q;
    cnt_d       = cnt_q;
    bit_d       = bit_q;
    shreg_d     = shreg_q;
    wvalid_o    = 1'b0;
    frame_err_o = 1'b0;

    if (!en_i) begin
      state_d = StIdle;
    end else begin
      unique case (state_q)
        StIdle: begin
          if (falling) begin
            state_d = StStart;
            cnt_d   = 4'd0;
          end
        end
        StStart: begin
          if (tick_x16_i) begin
            if (cnt_q != 4'd7) begin
              cnt_d = cnt_q + 4'd1;
            end else if (!sync2_q) begin
              // giữa start bit vẫn thấp: khung thật
              state_d = StData;
              cnt_d   = 4'd0;
              bit_d   = 3'd0;
            end else begin
              state_d = StIdle;  // nhiễu hẹp
            end
          end
        end
        StData: begin
          if (tick_x16_i) begin
            if (cnt_q != 4'd15) begin
              cnt_d = cnt_q + 4'd1;
            end else begin
              cnt_d   = 4'd0;
              shreg_d = {sync2_q, shreg_q[7:1]};  // LSB đến trước
              bit_d   = bit_q + 3'd1;
              if (bit_q == 3'd7) state_d = StStop;
            end
          end
        end
        StStop: begin
          if (tick_x16_i) begin
            if (cnt_q != 4'd15) begin
              cnt_d = cnt_q + 4'd1;
            end else begin
              state_d = StIdle;
              if (sync2_q) wvalid_o = 1'b1;
              else frame_err_o = 1'b1;
            end
          end
        end
        default: state_d = StIdle;
      endcase
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q <= StIdle;
      cnt_q   <= 4'd0;
      bit_q   <= 3'd0;
      shreg_q <= 8'd0;
    end else begin
      state_q <= state_d;
      cnt_q   <= cnt_d;
      bit_q   <= bit_d;
      shreg_q <= shreg_d;
    end
  end

  assign wdata_o = shreg_q;
  assign idle_o  = (state_q == StIdle);

endmodule
