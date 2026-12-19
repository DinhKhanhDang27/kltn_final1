// =============================================================================
// timer_wdt.sv — Watchdog bark rồi bite
//
// Tham chiếu: docs/ip/timer/timer_spec.md (BLK-TIMER-001), D51, D66, D67, D68.
// - Đếm tick khi active (en hiệu lực) && cfg hợp lệ (1 <= bark < bite) && !pause && chưa bite.
// - nxt = count + 1: nxt >= bark (lần đầu kể từ pet/bật) -> bark_evt_o; nxt >= bite -> rst_q = 1 (giữ tới reset).
// - Pet đúng magic nạp lại count = 0 và cho phép bark lại; pet thắng tick cùng cycle; sau bite pet bị bỏ qua.
// - Pet sai magic: badpet_evt_o và tăng badpet_cnt (bão hòa 255).
// - lock: chốt khi lock_i = 1 và active; sau đó active giữ giá trị đã chốt tới reset.
// =============================================================================
module timer_wdt (
    input  logic        clk_i,
    input  logic        rst_ni,
    input  logic        tick_i,
    input  logic        pause_i,
    input  logic        en_i,
    input  logic        lock_i,
    input  logic [31:0] bark_i,
    input  logic [31:0] bite_i,
    input  logic        pet_qe_i,
    input  logic [31:0] pet_val_i,
    output logic [31:0] count_o,
    output logic        active_o,
    output logic        locked_o,
    output logic        cfg_err_o,
    output logic [ 7:0] badpet_cnt_o,
    output logic        bark_evt_o,
    output logic        badpet_evt_o,
    output logic        rst_o
);

  localparam logic [31:0] PetMagic = 32'h5045_5421;

  logic [31:0] count_q, count_d;
  logic bark_seen_q, bark_seen_d;
  logic rst_q, rst_d;
  logic        lock_q;
  logic        en_lat_q;
  logic [ 7:0] badpet_q;
  logic [31:0] nxt;
  logic        cfg_ok;
  logic        pet_good;
  logic        run;

  assign active_o     = lock_q ? en_lat_q : en_i;
  assign cfg_ok       = (bark_i != 32'd0) && (bark_i < bite_i);
  assign cfg_err_o    = ~cfg_ok;
  assign pet_good     = pet_qe_i && (pet_val_i == PetMagic);
  assign nxt          = count_q + 32'd1;
  assign run          = tick_i && cfg_ok && !pause_i && !rst_q;

  assign bark_evt_o   = active_o && !pet_good && run && !bark_seen_q && (nxt >= bark_i);
  assign badpet_evt_o = pet_qe_i && (pet_val_i != PetMagic);

  always_comb begin
    count_d     = count_q;
    bark_seen_d = bark_seen_q;
    rst_d       = rst_q;
    if (!active_o) begin
      count_d     = '0;
      bark_seen_d = 1'b0;
    end else if (pet_good && !rst_q) begin
      count_d     = '0;
      bark_seen_d = 1'b0;
    end else if (run) begin
      count_d = nxt;
      if (nxt >= bark_i) bark_seen_d = 1'b1;
      if (nxt >= bite_i) rst_d = 1'b1;
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      count_q     <= '0;
      bark_seen_q <= 1'b0;
      rst_q       <= 1'b0;
      lock_q      <= 1'b0;
      en_lat_q    <= 1'b0;
      badpet_q    <= '0;
    end else begin
      count_q     <= count_d;
      bark_seen_q <= bark_seen_d;
      rst_q       <= rst_d;
      lock_q      <= lock_q | (lock_i & active_o);
      en_lat_q    <= active_o;
      if (badpet_evt_o && badpet_q != 8'hFF) badpet_q <= badpet_q + 8'd1;
    end
  end

  assign count_o      = count_q;
  assign locked_o     = lock_q;
  assign badpet_cnt_o = badpet_q;
  assign rst_o        = rst_q;

endmodule
