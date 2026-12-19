// =============================================================================
// sysctrl.sv — Điều khiển hệ thống: nhận dạng, trạng thái clock, boot mode, reset cause,
//              reset mềm, thanh ghi nháp, bộ điều khiển reset
//
// Tham chiếu: docs/ip/sysctrl/sysctrl_spec.md (BLK-SYSCTRL-001), D52, D69, D70, D71.
//
// Toàn bộ khối thanh ghi (sysctrl_reg_top) và bộ reset (sysctrl_rstctrl) chạy trên rst_por_ni, nên
// RESET_CAUSE và SCRATCH sống qua reset hệ thống (rst_sys_no) và chỉ mất sau reset nguồn.
// Bốn nguồn reset: nguồn (rst_por_ni), watchdog (wdt_rst_i), debugger (ndmreset_i), mềm (SOFT_RESET
// khóa 0xA5). Ba nguồn sau được gộp thành yêu cầu mức rst_req cho sysctrl_rstctrl và đồng thời đặt bit
// tương ứng của RESET_CAUSE (nhiều bit nếu nhiều nguồn cùng lúc). pll_locked_i và boot_sel_i là tín hiệu
// ngoài, không đồng bộ: mỗi tín hiệu qua bộ đồng bộ 2 FF trước khi đọc.
// =============================================================================
module sysctrl
  import sysctrl_reg_pkg::*;
#(
    parameter int unsigned SocTarget   = 0,
    parameter int unsigned ResetCycles = 16
) (
    input logic clk_i,
    input logic rst_por_ni,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Nguồn reset (mức, cùng clk_i) và tín hiệu ngoài
    input logic wdt_rst_i,
    input logic ndmreset_i,
    input logic pll_locked_i,
    input logic boot_sel_i,

    // Reset hệ thống cho toàn SoC (tích cực mức thấp, nhả đồng bộ)
    output logic rst_sys_no,

    // Reset riêng của CPU (D87): rst_sys_no, và giữ thấp khi CPU_CTRL.hold = 1 (sống qua reset hệ thống)
    output logic rst_cpu_no
);

  if (SocTarget > 1) begin : g_bad_target
    $error("sysctrl: SocTarget must be 0 (FPGA) or 1 (ASIC)");
  end

  localparam logic [31:0] IdValue = 32'h5359_5343;  // "SYSC"
  localparam logic [7:0] VerMajor = 8'd1;
  localparam logic [7:0] VerMinor = 8'd0;
  localparam logic [7:0] VerPatch = 8'd0;
  localparam logic [7:0] SoftResetKey = 8'hA5;

  sysctrl_reg2hw_t reg2hw;
  sysctrl_hw2reg_t hw2reg;

  /*AUTOLOGIC*/

  // Bộ đồng bộ 2 FF cho pll_locked_i và boot_sel_i (miền rst_por_ni, reset về 0)
  logic [1:0] pll_sync_q, boot_sync_q;
  always_ff @(posedge clk_i or negedge rst_por_ni) begin
    if (!rst_por_ni) begin
      pll_sync_q  <= 2'b00;
      boot_sync_q <= 2'b00;
    end else begin
      pll_sync_q  <= {pll_sync_q[0], pll_locked_i};
      boot_sync_q <= {boot_sync_q[0], boot_sel_i};
    end
  end

  // Reset mềm: chỉ khóa đúng mới kích; khóa sai bị bỏ qua
  logic sw_rst_req;
  assign sw_rst_req = reg2hw.soft_reset_key_qe && (reg2hw.soft_reset_key == SoftResetKey);

  // Gộp yêu cầu reset (mức)
  logic rst_req;
  assign rst_req = wdt_rst_i | ndmreset_i | sw_rst_req;

  // Phần cứng -> thanh ghi
  always_comb begin
    hw2reg                       = '0;
    hw2reg.id_id                 = IdValue;
    hw2reg.version_patch         = VerPatch;
    hw2reg.version_minor         = VerMinor;
    hw2reg.version_major         = VerMajor;
    hw2reg.target_target         = 1'(SocTarget);
    hw2reg.target_has_cause      = 1'b1;
    hw2reg.target_has_soft_rst   = 1'b1;
    hw2reg.target_has_boot_sel   = 1'b1;
    hw2reg.target_has_pll_sts    = 1'b1;
    hw2reg.target_reset_cycles   = 8'(ResetCycles);
    hw2reg.clk_status_pll_locked = pll_sync_q[1];
    hw2reg.boot_mode_boot_sel    = boot_sync_q[1];
    // por không có nguồn đặt bởi phần cứng: bit lấy giá trị 1 từ reset nguồn của thanh ghi
    hw2reg.reset_cause_por_set   = 1'b0;
    hw2reg.reset_cause_wdt_set   = wdt_rst_i;
    hw2reg.reset_cause_sw_set    = sw_rst_req;
    hw2reg.reset_cause_dm_set    = ndmreset_i;
  end

  /* sysctrl_reg_top AUTO_TEMPLATE (
       .clk_i (clk_i),
       .rst_ni (rst_por_ni),
       .apb_\(.*\) (apb_\1[]),
       .\(.*\)_[io] (\1[]),
     ); */
  sysctrl_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_por_ni),  // Templated
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  /* sysctrl_rstctrl AUTO_TEMPLATE (
       .rst_req_i (rst_req),
     ); */
  sysctrl_rstctrl #(
      .ResetCycles(ResetCycles)
  ) u_rstctrl (
      /*AUTOINST*/
      // Outputs
      .rst_sys_no  (rst_sys_no),
      // Inputs
      .clk_i   (clk_i),
      .rst_por_ni  (rst_por_ni),
      .rst_req_i  (rst_req)
  );  // Templated

  // rst_cpu_no là AND của hai tín hiệu đồng bộ clk_i (rst_sys_no và bit hold của thanh ghi miền rst_por):
  // bit hold chỉ đổi sau một lần ghi APB nên không đổi cùng cạnh với rst_sys_no nhả (ASM-005 của SPEC).
  assign rst_cpu_no = rst_sys_no & ~reg2hw.cpu_ctrl_hold;

endmodule
