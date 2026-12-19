// =============================================================================
// sld_virtual_jtag_sim.sv — MÔ HÌNH MÔ PHỎNG của primitive sld_virtual_jtag (chỉ dùng với cocotb)
//
// KHÔNG đưa vào Quartus (trùng tên với primitive thật). Viết lại độc lập cho đồ án, cùng danh sách cổng và
// tham số với $QUARTUS_ROOTDIR/libraries/megafunctions/sld_virtual_jtag.v để sysdbg_vjtag_altera biên dịch
// không đổi. Các tín hiệu "virtual JTAG" do testbench đặt trực tiếp vào các biến sim_* qua thứ bậc;
// tdo và ir_out do DUT cấp được chốt vào sim_tdo, sim_ir_out để testbench đọc.
// =============================================================================
module sld_virtual_jtag #(
    parameter sld_auto_instance_index = "NO",
    parameter sld_instance_index = 0,
    parameter sld_ir_width = 1,
    parameter sld_sim_n_scan = 0,
    parameter sld_sim_action = "UNUSED",
    parameter sld_sim_total_length = 0,
    parameter lpm_type = "sld_virtual_jtag",
    parameter lpm_hint = "UNUSED"
) (
    output logic                    tck,
    output logic                    tdi,
    output logic [sld_ir_width-1:0] ir_in,
    input  logic                    tdo,
    input  logic [sld_ir_width-1:0] ir_out,
    output logic                    virtual_state_cdr,
    output logic                    virtual_state_sdr,
    output logic                    virtual_state_e1dr,
    output logic                    virtual_state_pdr,
    output logic                    virtual_state_e2dr,
    output logic                    virtual_state_udr,
    output logic                    virtual_state_cir,
    output logic                    virtual_state_uir,
    output logic                    tms,
    output logic                    jtag_state_tlr,
    output logic                    jtag_state_rti,
    output logic                    jtag_state_sdrs,
    output logic                    jtag_state_cdr,
    output logic                    jtag_state_sdr,
    output logic                    jtag_state_e1dr,
    output logic                    jtag_state_pdr,
    output logic                    jtag_state_e2dr,
    output logic                    jtag_state_udr,
    output logic                    jtag_state_sirs,
    output logic                    jtag_state_cir,
    output logic                    jtag_state_sir,
    output logic                    jtag_state_e1ir,
    output logic                    jtag_state_pir,
    output logic                    jtag_state_e2ir,
    output logic                    jtag_state_uir
);

  // Do testbench đặt
  logic                    sim_tck = 1'b0;
  logic                    sim_tdi = 1'b0;
  logic [sld_ir_width-1:0] sim_ir_in = '0;
  logic                    sim_cdr = 1'b0;
  logic                    sim_sdr = 1'b0;
  logic                    sim_udr = 1'b0;
  // Quan sát
  logic                    sim_tdo;
  logic [sld_ir_width-1:0] sim_ir_out;

  assign tck                = sim_tck;
  assign tdi                = sim_tdi;
  assign ir_in              = sim_ir_in;
  assign virtual_state_cdr  = sim_cdr;
  assign virtual_state_sdr  = sim_sdr;
  assign virtual_state_udr  = sim_udr;
  assign sim_tdo            = tdo;
  assign sim_ir_out         = ir_out;

  assign virtual_state_e1dr = 1'b0;
  assign virtual_state_pdr  = 1'b0;
  assign virtual_state_e2dr = 1'b0;
  assign virtual_state_cir  = 1'b0;
  assign virtual_state_uir  = 1'b0;
  assign tms                = 1'b0;
  assign jtag_state_tlr     = 1'b0;
  assign jtag_state_rti     = 1'b0;
  assign jtag_state_sdrs    = 1'b0;
  assign jtag_state_cdr     = 1'b0;
  assign jtag_state_sdr     = 1'b0;
  assign jtag_state_e1dr    = 1'b0;
  assign jtag_state_pdr     = 1'b0;
  assign jtag_state_e2dr    = 1'b0;
  assign jtag_state_udr     = 1'b0;
  assign jtag_state_sirs    = 1'b0;
  assign jtag_state_cir     = 1'b0;
  assign jtag_state_sir     = 1'b0;
  assign jtag_state_e1ir    = 1'b0;
  assign jtag_state_pir     = 1'b0;
  assign jtag_state_e2ir    = 1'b0;
  assign jtag_state_uir     = 1'b0;

endmodule
