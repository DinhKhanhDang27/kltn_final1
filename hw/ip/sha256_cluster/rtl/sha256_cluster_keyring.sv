// =============================================================================
// sha256_cluster_keyring.sv — Keyring HMAC: bộ đệm key, 4 keyslot, trạng thái ipad/opad
//
// Tham chiếu: doc/SPEC.md (BLK-SHA256CL-001) REQ-FUNC-006, FIPS 198-1 §4, D34, D39, D41.
//
// Luồng nạp key (KEY_CMD.load):
//   1. Firmware ghi 16 word vào KEY_DATA (bộ đệm, con trỏ quay vòng), KEY_LEN, KEY_SEL rồi KEY_CMD.load.
//   2. Lệnh được ghi nhận thành "chờ" (busy = 1). Ingress hoãn nó tới khi không còn message HMAC đang
//      chạy (D41), rồi báo load_start_i: slot bị vô hiệu, ingress phát 2 job khóa (K xor ipad, K xor opad)
//      cho 2 lane liên tiếp, engine tính ở chế độ RAW.
//   3. Kết quả (trạng thái chuỗi) về từ collect; khi đủ ipad và opad: slot hợp lệ, busy = 0 và bộ đệm
//      key được xóa về 0 (INV-002).
// KEY_CMD.clear: sau khi ingress báo clear_exec_i, slot bị vô hiệu và bộ đệm xóa.
// Key không có đường đọc ngược; byte có chỉ số ≥ KEY_LEN được che về 0 khi đọc ra (key_rd_word_o).
// Khi busy = 1: ghi KEY_DATA và lệnh mới bị bỏ.
// =============================================================================
module sha256_cluster_keyring
  import sha256_cluster_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,
    input logic soft_rst_i,  // xung: bỏ lệnh đang chờ/đang tính, xóa bộ đệm (giữ slot hợp lệ)

    // Từ thanh ghi
    input logic [ 1:0] key_sel_i,
    input logic [ 6:0] key_len_i,
    input logic [31:0] key_data_i,
    input logic        key_data_qe_i,
    input logic        key_load_i,
    input logic        key_clear_i,

    // Tới thanh ghi / ingress
    output logic [NumKeySlots-1:0] key_valid_o,
    output logic                   key_busy_o,
    output logic                   key_err_set_o,      // xung: KEY_LEN > 64 lúc load
    output logic                   key_cmd_pend_o,
    output logic                   key_cmd_is_load_o,
    output logic [            1:0] key_cmd_slot_o,

    // Với ingress
    input  logic        key_load_start_i,
    input  logic        key_clear_exec_i,
    input  logic [ 3:0] key_rd_idx_i,
    output logic [31:0] key_rd_word_o,

    // Kết quả job khóa từ collect
    input logic              key_res_valid_i,
    input job_kind_e         key_res_kind_i,
    input logic      [  1:0] key_res_slot_i,
    input logic      [255:0] key_res_digest_i,

    // Tới các lane
    output logic [NumKeySlots-1:0][255:0] ipad_state_o,
    output logic [NumKeySlots-1:0][255:0] opad_state_o
);

  logic [15:0][31:0] buf_q;
  logic [3:0] wptr_q;
  logic [6:0] len_q;
  logic [1:0] slot_q;
  logic pend_q;  // lệnh chờ ingress thực hiện
  logic is_load_q;
  logic busy_q;
  logic computing_q;  // đã phát job khóa, chờ kết quả
  logic got_ipad_q;
  logic got_opad_q;
  logic [NumKeySlots-1:0] valid_q;
  logic [NumKeySlots-1:0][255:0] ipad_q;
  logic [NumKeySlots-1:0][255:0] opad_q;

  logic res_ipad;
  logic res_opad;
  logic done_now;  // cả hai kết quả đã về (tính cả kết quả của cycle này)
  assign res_ipad = key_res_valid_i && (key_res_kind_i == JobKeyIpad);
  assign res_opad = key_res_valid_i && (key_res_kind_i == JobKeyOpad);
  assign done_now = computing_q && (got_ipad_q || res_ipad) && (got_opad_q || res_opad);

  logic clear_buf;
  logic load_bad;
  assign load_bad  = key_load_i && !busy_q && (key_len_i > 7'd64);
  assign clear_buf = done_now || key_clear_exec_i || load_bad || soft_rst_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      buf_q       <= '0;
      wptr_q      <= 4'd0;
      len_q       <= 7'd0;
      slot_q      <= 2'd0;
      pend_q      <= 1'b0;
      is_load_q   <= 1'b0;
      busy_q      <= 1'b0;
      computing_q <= 1'b0;
      got_ipad_q  <= 1'b0;
      got_opad_q  <= 1'b0;
      valid_q     <= '0;
      ipad_q      <= '0;
      opad_q      <= '0;
    end else begin
      // Ghi key vào bộ đệm (bị bỏ khi busy)
      if (key_data_qe_i && !busy_q) begin
        buf_q[wptr_q] <= key_data_i;
        wptr_q        <= wptr_q + 4'd1;
      end

      // Nhận lệnh
      if (!busy_q) begin
        if (key_load_i && !load_bad) begin
          pend_q    <= 1'b1;
          is_load_q <= 1'b1;
          busy_q    <= 1'b1;
          slot_q    <= key_sel_i;
          len_q     <= key_len_i;
        end else if (key_clear_i && !key_load_i) begin
          pend_q    <= 1'b1;
          is_load_q <= 1'b0;
          busy_q    <= 1'b1;
          slot_q    <= key_sel_i;
        end
      end

      // Ingress thực hiện lệnh
      if (key_load_start_i) begin
        pend_q          <= 1'b0;
        computing_q     <= 1'b1;
        got_ipad_q      <= 1'b0;
        got_opad_q      <= 1'b0;
        valid_q[slot_q] <= 1'b0;
      end
      if (key_clear_exec_i) begin
        pend_q          <= 1'b0;
        busy_q          <= 1'b0;
        valid_q[slot_q] <= 1'b0;
      end

      // Kết quả job khóa
      if (res_ipad) begin
        ipad_q[key_res_slot_i] <= key_res_digest_i;
        got_ipad_q             <= 1'b1;
      end
      if (res_opad) begin
        opad_q[key_res_slot_i] <= key_res_digest_i;
        got_opad_q             <= 1'b1;
      end
      if (done_now) begin
        valid_q[slot_q] <= 1'b1;
        busy_q          <= 1'b0;
        computing_q     <= 1'b0;
        got_ipad_q      <= 1'b0;
        got_opad_q      <= 1'b0;
      end

      if (clear_buf) begin
        buf_q  <= '0;
        wptr_q <= 4'd0;
      end

      // Hủy mềm: bỏ lệnh đang chờ hoặc đang tính (slot đang nạp giữ trạng thái không hợp lệ)
      if (soft_rst_i) begin
        pend_q      <= 1'b0;
        busy_q      <= 1'b0;
        computing_q <= 1'b0;
        got_ipad_q  <= 1'b0;
        got_opad_q  <= 1'b0;
      end
    end
  end

  // Đọc word key cho ingress, che byte có chỉ số ≥ len về 0
  always_comb begin
    key_rd_word_o = buf_q[key_rd_idx_i];
    for (int j = 0; j < 4; j++) begin
      if ((7'(key_rd_idx_i) << 2) + 7'(j) >= len_q) begin
        key_rd_word_o[31-8*j-:8] = 8'd0;
      end
    end
  end

  assign key_valid_o       = valid_q;
  assign key_busy_o        = busy_q;
  assign key_err_set_o     = load_bad;
  assign key_cmd_pend_o    = pend_q;
  assign key_cmd_is_load_o = is_load_q;
  assign key_cmd_slot_o    = slot_q;
  assign ipad_state_o      = ipad_q;
  assign opad_state_o      = opad_q;

endmodule
