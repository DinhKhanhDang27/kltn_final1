// =============================================================================
// dma_engine.sv — lõi DMA một kênh MEM2STREAM (D94)
//
// Đọc LEN byte từ SRC_ADDR bằng burst INCR (tối đa DmaMaxBurst beat, không vượt biên 4 KB, một burst outstanding)
// và đẩy ra AXI4-Stream. Bộ nhớ little-endian, cụm SHA-256 nhận byte đầu ở tdata[31:24] nên mỗi word bị đảo byte.
// tkeep dồn trái ở beat cuối; tlast ở beat cuối của message; tuser giữ suốt message.
// R đi thẳng ra AXIS (rready = tready): valid/payload của AXIS ổn định vì R từ slave ổn định tới khi có ready.
// RRESP lỗi: vẫn đẩy đủ beat, đặt err. LEN = 0: không chuyển, err = 1, done = 1. START khi bận: bỏ qua.
// =============================================================================
module dma_engine #(
    parameter int unsigned DmaMaxBurst = 16
) (
    input logic clk_i,
    input logic rst_ni,

    // Từ thanh ghi
    input logic        start_i,
    input logic [31:0] src_addr_i,
    input logic [31:0] len_i,
    input logic [52:0] tuser_i,

    // Tới thanh ghi
    output logic        busy_o,
    output logic        done_o,
    output logic        err_o,
    output logic [31:0] bytes_done_o,
    output logic        done_pulse_o,

    // AXI4 master, chỉ kênh đọc
    output logic        m_arvalid_o,
    input  logic        m_arready_i,
    output logic [31:0] m_araddr_o,
    output logic [ 7:0] m_arlen_o,
    input  logic        m_rvalid_i,
    output logic        m_rready_o,
    input  logic [31:0] m_rdata_i,
    input  logic [ 1:0] m_rresp_i,
    input  logic        m_rlast_i,

    // AXI4-Stream tới cụm SHA-256
    output logic        msg_tvalid_o,
    input  logic        msg_tready_i,
    output logic [31:0] msg_tdata_o,
    output logic [ 3:0] msg_tkeep_o,
    output logic        msg_tlast_o,
    output logic [52:0] msg_tuser_o
);

  if (DmaMaxBurst < 1 || DmaMaxBurst > 16) begin : g_bad_burst
    $error("dma_engine: DmaMaxBurst must be in 1..16");
  end

  typedef enum logic [1:0] {
    StIdle,
    StAr,    // phát AR
    StData   // nhận R và đẩy AXIS
  } state_e;

  state_e state_q;
  logic [31:0] addr_q, beats_left_q;
  logic [ 1:0] last_bytes_q;  // số byte hợp lệ của word cuối − 1 (0…3)
  logic [52:0] tuser_q;
  logic [ 7:0] len_q;  // arlen của burst hiện tại
  logic err_q, done_q;
  logic [31:0] bytes_q;

  // arlen (= số beat − 1) của burst bắt đầu tại addr, còn left beat: min(DmaMaxBurst, tới biên 4 KB, left)
  function automatic logic [7:0] burst_len(input logic [31:0] addr, input logic [31:0] left);
    logic [31:0] n, to_4k;
    to_4k = 32'd1024 - {22'd0, addr[11:2]};
    n = 32'(DmaMaxBurst);
    if (to_4k < n) n = to_4k;
    if (left < n) n = left;
    return 8'(n - 32'd1);
  endfunction

  assign busy_o = (state_q != StIdle);
  assign done_o = done_q;
  assign err_o = err_q;
  assign bytes_done_o = bytes_q;

  assign m_arvalid_o = (state_q == StAr);
  assign m_araddr_o = addr_q;
  assign m_arlen_o = len_q;

  logic last_msg_beat;
  assign last_msg_beat = (beats_left_q == 32'd1);

  assign m_rready_o = (state_q == StData) && msg_tready_i;
  assign msg_tvalid_o = (state_q == StData) && m_rvalid_i;
  assign msg_tdata_o = {m_rdata_i[7:0], m_rdata_i[15:8], m_rdata_i[23:16], m_rdata_i[31:24]};
  assign msg_tlast_o = last_msg_beat && m_rlast_i;
  assign msg_tuser_o = tuser_q;

  always_comb begin
    msg_tkeep_o = 4'b1111;
    if (last_msg_beat) begin
      unique case (last_bytes_q)
        2'd0: msg_tkeep_o = 4'b1000;
        2'd1: msg_tkeep_o = 4'b1100;
        2'd2: msg_tkeep_o = 4'b1110;
        default: msg_tkeep_o = 4'b1111;
      endcase
    end
  end

  logic r_hs;
  assign r_hs = m_rvalid_i && m_rready_o;
  assign done_pulse_o = (state_q == StData) && r_hs && last_msg_beat && m_rlast_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q      <= StIdle;
      addr_q       <= '0;
      beats_left_q <= '0;
      last_bytes_q <= '0;
      tuser_q      <= '0;
      len_q        <= '0;
      err_q        <= 1'b0;
      done_q       <= 1'b0;
      bytes_q      <= '0;
    end else begin
      unique case (state_q)
        StIdle: begin
          if (start_i) begin
            tuser_q <= tuser_i;
            err_q   <= 1'b0;
            done_q  <= 1'b0;
            bytes_q <= '0;
            if (len_i == 32'd0) begin
              err_q  <= 1'b1;
              done_q <= 1'b1;
            end else begin
              addr_q <= {src_addr_i[31:2], 2'b00};
              // beats = ceil(len / 4)
              beats_left_q <= (len_i >> 2) + {31'd0, (len_i[1:0] != 2'b00)};
              last_bytes_q <= len_i[1:0] - 2'd1;  // len mod 4 = 0 → 3 (4 byte)
              state_q <= StAr;
              len_q <= burst_len(
                  {src_addr_i[31:2], 2'b00}, (len_i >> 2) + {31'd0, (len_i[1:0] != 2'b00)}
              );
            end
          end
        end
        StAr: begin
          // len_q giữ ổn định tới khi AR bắt tay
          if (m_arready_i) state_q <= StData;
        end
        StData: begin
          if (r_hs) begin
            if (m_rresp_i != 2'b00) err_q <= 1'b1;
            bytes_q      <= bytes_q + ((last_msg_beat) ? 32'(last_bytes_q) + 32'd1 : 32'd4);
            beats_left_q <= beats_left_q - 32'd1;
            addr_q       <= addr_q + 32'd4;
            if (m_rlast_i) begin
              if (last_msg_beat) begin
                state_q <= StIdle;
                done_q  <= 1'b1;
              end else begin
                state_q <= StAr;
                len_q   <= burst_len(addr_q + 32'd4, beats_left_q - 32'd1);
              end
            end
          end
        end
        default: state_q <= StIdle;
      endcase
    end
  end

endmodule
