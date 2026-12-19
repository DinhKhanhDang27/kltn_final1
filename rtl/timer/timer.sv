// =============================================================================
// timer.sv — Hai timer 32 bit + watchdog bark/bite, thanh ghi APB
//
// Tham chiếu: docs/ip/timer/timer_spec.md (BLK-TIMER-001), D51, D66, D67, D68.
// Bộ chia PRESCALE chạy tự do: tick khi pre_q >= div (rồi pre_q = 0), nên một tick mỗi div+1 clock.
// Hai kênh timer_chan và timer_wdt dùng chung tick. Chế độ 64 bit (D91): timer_count64 thay hai kênh, irq_timer_o là mức. Ngắt gộp irq_o = |(INTR_STATE & INTR_ENABLE).
// wdt_rst_o là mức, giữ 1 tới khi rst_ni (reset hệ thống do SYSCTRL tạo) xóa.
// =============================================================================
module timer
  import timer_reg_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Watchdog
    input  logic wdt_pause_i,
    output logic wdt_rst_o,

    // Ngắt mức gộp
    output logic irq_o,

    // Ngắt thời gian mức của chế độ 64 bit (nối irq_timer_i của Ibex, D91)
    output logic irq_timer_o
);

  timer_reg2hw_t reg2hw;
  timer_hw2reg_t hw2reg;

  /* timer_reg_top AUTO_TEMPLATE (
       .clk_i (clk_i),
       .apb_\(.*\) (apb_\1[]),
       .\(.*\)_[io] (\1[]),
     ); */
  timer_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  // ---------------------------------------------------------------------------
  // Bộ chia tick chung
  // ---------------------------------------------------------------------------
  logic [15:0] pre_q;
  logic        tick;

  assign tick = (pre_q >= reg2hw.prescale_div);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) pre_q <= '0;
    else if (tick) pre_q <= '0;
    else pre_q <= pre_q + 16'd1;
  end

  // ---------------------------------------------------------------------------
  // Hai kênh timer
  // ---------------------------------------------------------------------------
  logic hit0, hit1, mode64;
  logic [31:0] count0, count1;
  logic [63:0] count64;
  logic level64;

  // Chế độ 64 bit (D91): hai kênh 32 bit bị vô hiệu (en = 0), bộ đếm 64 bit dùng TIMER0_CTRL.en và hai thanh ghi CMP
  assign mode64 = reg2hw.timer0_ctrl_mode64;

  timer_chan u_chan0 (
      .clk_i,
      .rst_ni,
      .tick_i    (tick),
      .en_i      (reg2hw.timer0_ctrl_en & ~mode64),
      .periodic_i(reg2hw.timer0_ctrl_periodic),
      .cmp_i     (reg2hw.timer0_cmp_cmp),
      .count_o   (count0),
      .done_o    (hw2reg.timer0_ctrl_done),
      .hit_o     (hit0)
  );

  timer_chan u_chan1 (
      .clk_i,
      .rst_ni,
      .tick_i    (tick),
      .en_i      (reg2hw.timer1_ctrl_en & ~mode64),
      .periodic_i(reg2hw.timer1_ctrl_periodic),
      .cmp_i     (reg2hw.timer1_cmp_cmp),
      .count_o   (count1),
      .done_o    (hw2reg.timer1_ctrl_done),
      .hit_o     (hit1)
  );

  timer_count64 u_count64 (
      .clk_i,
      .rst_ni,
      .tick_i (tick),
      .en_i   (reg2hw.timer0_ctrl_en & mode64),
      .cmp_i  ({reg2hw.timer1_cmp_cmp, reg2hw.timer0_cmp_cmp}),
      .count_o(count64),
      .level_o(level64)
  );

  assign hw2reg.timer0_count_count = mode64 ? count64[31:0] : count0;
  assign hw2reg.timer1_count_count = mode64 ? count64[63:32] : count1;
  assign irq_timer_o = level64;

  // ---------------------------------------------------------------------------
  // Watchdog
  // ---------------------------------------------------------------------------
  logic bark_evt, badpet_evt;

  timer_wdt u_wdt (
      .clk_i,
      .rst_ni,
      .tick_i      (tick),
      .pause_i     (wdt_pause_i),
      .en_i        (reg2hw.wdt_ctrl_en),
      .lock_i      (reg2hw.wdt_ctrl_lock),
      .bark_i      (reg2hw.wdt_bark_bark),
      .bite_i      (reg2hw.wdt_bite_bite),
      .pet_qe_i    (reg2hw.wdt_pet_magic_qe),
      .pet_val_i   (reg2hw.wdt_pet_magic),
      .count_o     (hw2reg.wdt_count_count),
      .active_o    (hw2reg.wdt_ctrl_active),
      .locked_o    (hw2reg.wdt_ctrl_locked),
      .cfg_err_o   (hw2reg.wdt_ctrl_cfg_err),
      .badpet_cnt_o(hw2reg.wdt_badpet_count),
      .bark_evt_o  (bark_evt),
      .badpet_evt_o(badpet_evt),
      .rst_o       (wdt_rst_o)
  );

  // ---------------------------------------------------------------------------
  // Ngắt
  // ---------------------------------------------------------------------------
  assign hw2reg.intr_state_timer0_set = hit0;
  assign hw2reg.intr_state_timer1_set = hit1;
  assign hw2reg.intr_state_wdt_bark_set = bark_evt;
  assign hw2reg.intr_state_wdt_badpet_set = badpet_evt;

  assign irq_o = (reg2hw.intr_state_timer0 & reg2hw.intr_enable_timer0)
               | (reg2hw.intr_state_timer1 & reg2hw.intr_enable_timer1)
               | (reg2hw.intr_state_wdt_bark & reg2hw.intr_enable_wdt_bark)
               | (reg2hw.intr_state_wdt_badpet & reg2hw.intr_enable_wdt_badpet);

endmodule
