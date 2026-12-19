// =============================================================================
// gpio.sv — GPIO: NumOut chân ra ghi nguyên tử, NumIn chân vào có lọc nảy, ngắt theo sườn
//
// Tham chiếu: docs/ip/gpio/gpio_spec.md (BLK-GPIO-001), D50, D63. Tham khảo ý tưởng: OpenTitan gpio
// (docs/references/opensource/opentitan_gpio). Không chép mã.
//
// Đầu ra: out_q là giá trị gpio_out_o. Ghi DATA_OUT/OUT_SET/OUT_CLR/OUT_TGL tạo xung qe một cycle
//   sau lần ghi (reggen), và out_q cập nhật ở cạnh clock kế tiếp. APB tuần tự nên không bao giờ có
//   hai xung qe cùng cycle; chuỗi if/else if chỉ để định nghĩa thứ tự ưu tiên DATA_OUT > SET > CLR > TGL.
// Đầu vào: gpio_filter (đồng bộ 2 FF, lọc nảy) → val; val_q là val trễ một cycle;
//   rise = val & ~val_q, fall = ~val & val_q.
// Ngắt: sự kiện = (rise & INTR_RISE_EN) | (fall & INTR_FALL_EN) đặt bit INTR_STATUS (set thắng lệnh xóa
//   w1c cùng cycle, do reggen); irq_o = |(INTR_STATUS & INTR_EN) (mức, tổ hợp từ thanh ghi).
// =============================================================================
module gpio
  import gpio_reg_pkg::*;
#(
    parameter int unsigned NumOut = 32,
    parameter int unsigned NumIn  = 32
) (
    input logic clk_i,
    input logic rst_ni,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Chân ngoài
    input  logic [ NumIn-1:0] gpio_in_i,
    output logic [NumOut-1:0] gpio_out_o,

    // Ngắt mức (PLIC nguồn 2)
    output logic irq_o
);

  localparam int unsigned FilterCntWidth = 20;

  if (NumOut < 1 || NumOut > 32) begin : g_bad_num_out
    $error("gpio: NumOut must be in 1..32");
  end
  if (NumIn < 1 || NumIn > 32) begin : g_bad_num_in
    $error("gpio: NumIn must be in 1..32");
  end

  gpio_reg2hw_t reg2hw;
  gpio_hw2reg_t hw2reg;

  /*AUTOLOGIC*/

  // ---------------------------------------------------------------------------
  // Khối thanh ghi (APB4)
  // ---------------------------------------------------------------------------
  /* gpio_reg_top AUTO_TEMPLATE (
       .apb_\(.*\) (apb_\1[]),
       .reg2hw_o (reg2hw),
       .hw2reg_i (hw2reg),
     ); */
  gpio_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  // ---------------------------------------------------------------------------
  // Đầu ra
  // ---------------------------------------------------------------------------
  logic [NumOut-1:0] out_q, out_d;

  always_comb begin
    out_d = out_q;
    if (reg2hw.data_out_value_qe) begin
      out_d = reg2hw.data_out_value[NumOut-1:0];
    end else if (reg2hw.out_set_mask_qe) begin
      out_d = out_q | reg2hw.out_set_mask[NumOut-1:0];
    end else if (reg2hw.out_clr_mask_qe) begin
      out_d = out_q & ~reg2hw.out_clr_mask[NumOut-1:0];
    end else if (reg2hw.out_tgl_mask_qe) begin
      out_d = out_q ^ reg2hw.out_tgl_mask[NumOut-1:0];
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) out_q <= '0;
    else out_q <= out_d;
  end

  assign gpio_out_o = out_q;

  // ---------------------------------------------------------------------------
  // Đầu vào: đồng bộ, lọc nảy, phát hiện sườn
  // ---------------------------------------------------------------------------
  logic [NumIn-1:0] in_val, in_val_q;
  logic [NumIn-1:0] rise, fall, ev_set;

  gpio_filter #(
      .Width   (NumIn),
      .CntWidth(FilterCntWidth)
  ) u_filter (
      .clk_i      (clk_i),
      .rst_ni     (rst_ni),
      .pin_i      (gpio_in_i),
      .filter_en_i(reg2hw.filter_en_mask[NumIn-1:0]),
      .cycles_i   (reg2hw.filter_cycles_cycles),
      .val_o      (in_val)
  );

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) in_val_q <= '0;
    else in_val_q <= in_val;
  end

  assign rise = in_val & ~in_val_q;
  assign fall = ~in_val & in_val_q;
  assign ev_set = (rise & reg2hw.intr_rise_en_mask[NumIn-1:0]) |
      (fall & reg2hw.intr_fall_en_mask[NumIn-1:0]);

  // ---------------------------------------------------------------------------
  // Nối với khối thanh ghi và ngắt
  // ---------------------------------------------------------------------------
  assign hw2reg.data_out_rb_value = 32'(out_q);
  assign hw2reg.data_in_value = 32'(in_val);
  assign hw2reg.intr_status_events_set = 32'(ev_set);
  assign hw2reg.cfg_num_out = 8'(NumOut);
  assign hw2reg.cfg_num_in = 8'(NumIn);

  assign irq_o = |(reg2hw.intr_status_events[NumIn-1:0] & reg2hw.intr_en_mask[NumIn-1:0]);

endmodule
