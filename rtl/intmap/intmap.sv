// =============================================================================
// intmap.sv — Gom ngắt mức cho Ibex (D86, D90): irq_fast_o = irq_i & ENABLE, irq_software_o = SW_IRQ.set
//
// Tham chiếu: intmap_spec.md (BLK-INTMAP-001). Nguồn ngắt là mức và đã đồng bộ clk_i ở IP nguồn (không có CDC ở đây).
// Không chốt: ngắt giữ tới khi IP nguồn hạ mức (xóa cờ ở IP nguồn). irq_external_i của Ibex nối 0 ở top.
// =============================================================================
module intmap
  import intmap_reg_pkg::*;
#(
    parameter int unsigned NumSources = 15
) (
    input logic clk_i,
    input logic rst_ni,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Nguồn ngắt mức
    input logic [NumSources-1:0] irq_i,

    // Tới Ibex
    output logic [NumSources-1:0] irq_fast_o,
    output logic                  irq_software_o
);

  if (NumSources != 15) begin : g_bad_sources
    $error("intmap: NumSources must be 15 (irq_fast_i của Ibex có 15 bit)");
  end

  intmap_reg2hw_t reg2hw;
  intmap_hw2reg_t hw2reg;

  /*AUTOLOGIC*/

  /* intmap_reg_top AUTO_TEMPLATE (
       .clk_i (clk_i),
       .rst_ni (rst_ni),
       .apb_\(.*\) (apb_\1[]),
       .\(.*\)_[io] (\1[]),
     ); */
  intmap_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),  // Templated
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  logic [NumSources-1:0] pending;
  assign pending = irq_i & reg2hw.enable_mask;

  assign hw2reg.raw_level = irq_i;
  assign hw2reg.status_pending = pending;

  assign irq_fast_o = pending;
  assign irq_software_o = reg2hw.sw_irq_set;

endmodule
