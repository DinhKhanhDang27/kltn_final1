// =============================================================================
// sysdbg_vjtag_altera.sv — Bộ bọc sld_virtual_jtag (Quartus) thành giao diện quét di động của sysdbg_dtm
//
// CHỈ DÙNG TRÊN FPGA Altera/Intel (D53). Tham chiếu: sysdbg_spec.md (BLK-SYSDBG-001) mục "Giao tiếp ngoài";
// định nghĩa primitive: $QUARTUS_ROOTDIR/libraries/megafunctions/sld_virtual_jtag.v.
//
// sld_virtual_jtag đã giải mã sẵn trạng thái TAP của chuỗi JTAG thật (cáp USB-Blaster) thành các tín hiệu
// "virtual state" theo từng instance, và giữ một thanh ghi IR ảo (ir_in) do host ghi qua Virtual IR scan.
// Ánh xạ sang giao diện của sysdbg_dtm:
//   tck                -> clk_tck_o      virtual_state_cdr -> capture_o
//   ir_in              -> ir_o           virtual_state_sdr -> shift_o
//   tdi                -> tdi_o          virtual_state_udr -> update_o
//   tdo_i              -> tdo
// ir_in của primitive reset về 0 (BYPASS trong DTM): host phải ghi IR = 0x01 (IDCODE) / 0x10 / 0x11 trước
// khi quét DR. Không có chân TRST: rst_tck_no được nhả đồng bộ vào miền tck (đặt bất đồng bộ bởi rst_ni).
//
// Chưa biên dịch bằng Quartus trong đợt này (D54): phiên chính tổng hợp một lượt sau khi gộp.
// =============================================================================
module sysdbg_vjtag_altera #(
    parameter int unsigned IrWidth = 5,
    parameter int unsigned InstanceIndex = 0
) (
    input logic rst_ni,  // reset nguồn bất đồng bộ (rst_por_ni)

    output logic               clk_tck_o,
    output logic               rst_tck_no,
    output logic [IrWidth-1:0] ir_o,
    output logic               capture_o,
    output logic               shift_o,
    output logic               update_o,
    output logic               tdi_o,
    input  logic               tdo_i
);

  logic [1:0] rst_sync_q;

  // Nhả reset đồng bộ với tck (hai FF), đặt bất đồng bộ
  always_ff @(posedge clk_tck_o or negedge rst_ni) begin : p_rst_sync
    if (!rst_ni) rst_sync_q <= 2'b00;
    else rst_sync_q <= {rst_sync_q[0], 1'b1};
  end

  assign rst_tck_no = rst_sync_q[1] & rst_ni;

  sld_virtual_jtag #(
      .sld_auto_instance_index("YES"),
      .sld_instance_index     (InstanceIndex),
      .sld_ir_width           (IrWidth)
  ) u_vjtag (
      .tck               (clk_tck_o),
      .tdi               (tdi_o),
      .ir_in             (ir_o),
      .tdo               (tdo_i),
      .ir_out            ('0),
      .virtual_state_cdr (capture_o),
      .virtual_state_sdr (shift_o),
      .virtual_state_e1dr(),
      .virtual_state_pdr (),
      .virtual_state_e2dr(),
      .virtual_state_udr (update_o),
      .virtual_state_cir (),
      .virtual_state_uir (),
      .tms               (),
      .jtag_state_tlr    (),
      .jtag_state_rti    (),
      .jtag_state_sdrs   (),
      .jtag_state_cdr    (),
      .jtag_state_sdr    (),
      .jtag_state_e1dr   (),
      .jtag_state_pdr    (),
      .jtag_state_e2dr   (),
      .jtag_state_udr    (),
      .jtag_state_sirs   (),
      .jtag_state_cir    (),
      .jtag_state_sir    (),
      .jtag_state_e1ir   (),
      .jtag_state_pir    (),
      .jtag_state_e2ir   (),
      .jtag_state_uir    ()
  );

endmodule
