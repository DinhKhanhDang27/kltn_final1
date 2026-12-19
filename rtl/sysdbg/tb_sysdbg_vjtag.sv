// =============================================================================
// tb_sysdbg_vjtag.sv — Top chỉ dành cho mô phỏng: sysdbg_vjtag_altera + mô hình sld_virtual_jtag + sysdbg_dtm
//
// Kiểm đường FPGA: các sim_* của mô hình sld_virtual_jtag (đặt qua thứ bậc u_wrap.u_vjtag) -> bộ bọc ->
// sysdbg_dtm -> cổng DMI. Không dùng khi tổng hợp.
// =============================================================================
module tb_sysdbg_vjtag (
    input  logic        clk_i,
    input  logic        rst_ni,
    output logic        tdo_o,
    output logic        dmi_req_valid_o,
    input  logic        dmi_req_ready_i,
    output logic [ 6:0] dmi_req_addr_o,
    output logic [31:0] dmi_req_data_o,
    output logic [ 1:0] dmi_req_op_o,
    input  logic        dmi_resp_valid_i,
    output logic        dmi_resp_ready_o,
    input  logic [31:0] dmi_resp_data_i,
    input  logic [ 1:0] dmi_resp_resp_i,
    output logic        dmi_rst_no
);

  logic       clk_tck;
  logic       rst_tck_n;
  logic [4:0] ir;
  logic       capture;
  logic       shift;
  logic       update;
  logic       tdi;

  sysdbg_vjtag_altera #(
      .IrWidth(5)
  ) u_wrap (
      .rst_ni    (rst_ni),
      .clk_tck_o (clk_tck),
      .rst_tck_no(rst_tck_n),
      .ir_o      (ir),
      .capture_o (capture),
      .shift_o   (shift),
      .update_o  (update),
      .tdi_o     (tdi),
      .tdo_i     (tdo_o)
  );

  sysdbg_dtm #(
      .AbitsWidth(7)
  ) u_dtm (
      .clk_tck_i       (clk_tck),
      .rst_tck_ni      (rst_tck_n),
      .ir_i            (ir),
      .capture_i       (capture),
      .shift_i         (shift),
      .update_i        (update),
      .tdi_i           (tdi),
      .tdo_o           (tdo_o),
      .clk_i           (clk_i),
      .rst_ni          (rst_ni),
      .dmi_req_valid_o (dmi_req_valid_o),
      .dmi_req_ready_i (dmi_req_ready_i),
      .dmi_req_addr_o  (dmi_req_addr_o),
      .dmi_req_data_o  (dmi_req_data_o),
      .dmi_req_op_o    (dmi_req_op_o),
      .dmi_resp_valid_i(dmi_resp_valid_i),
      .dmi_resp_ready_o(dmi_resp_ready_o),
      .dmi_resp_data_i (dmi_resp_data_i),
      .dmi_resp_resp_i (dmi_resp_resp_i),
      .dmi_rst_no      (dmi_rst_no)
  );

endmodule
