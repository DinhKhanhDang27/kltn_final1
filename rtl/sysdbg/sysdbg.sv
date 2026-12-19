// =============================================================================
// sysdbg.sv — SYSDBG top: sysdbg_dtm (đồ án) + dm_top (pulp-platform/riscv-dbg, vendor)
//
// Tham chiếu: sysdbg_spec.md (BLK-SYSDBG-001); Debug Spec 0.13.2; D47, D53, D54; soc_spec mục 8.2.
// NumHarts = 1. Debug Module ở miền clk_i, reset bằng rst_por_ni (reset nguồn, KHÔNG phải reset hệ thống:
// debugger phải sống qua ndmreset). DmBaseAddr = 0x1A11_0000 khớp tham số mặc định của Ibex
// (DmHaltAddr = base + 0x800, DmExceptionAddr = base + 0x808).
//
// Cổng bộ nhớ slave (debug ROM/RAM, 4 KB): giao thức req/gnt/rvalid của OBI rút gọn. dm_top luôn sẵn sàng
// (gnt = 1) và trả dữ liệu ở chu kỳ sau yêu cầu (rvalid = req đã được cấp, trễ 1 chu kỳ), như dm_obi_top
// của upstream. Cổng SBA master: req giữ tới khi gnt; rvalid/rdata/err là phản hồi một lần cho mỗi yêu cầu.
//
// FILE NÀY KHÔNG NẰM TRONG MANIFEST (xem SPEC TBD-001): biên dịch cùng các file vendor trong
// vendor/riscv_dbg bằng dv/run_dm_adhoc.py.
// =============================================================================
module sysdbg #(
    parameter logic [31:0] DmBaseAddr = 32'h1A11_0000,
    parameter logic [31:0] IdcodeValue = 32'h15D1_7DB3,
    parameter int unsigned IdleCycles = 1
) (
    input logic clk_i,
    input logic rst_por_ni,

    // Giao diện quét (miền clk_tck_i)
    input  logic       clk_tck_i,
    input  logic       rst_tck_ni,
    input  logic [4:0] ir_i,
    input  logic       capture_i,
    input  logic       shift_i,
    input  logic       update_i,
    input  logic       tdi_i,
    output logic       tdo_o,

    // Tới CPU / SYSCTRL
    output logic debug_req_o,
    output logic ndmreset_o,
    input  logic ndmreset_ack_i,
    output logic dmactive_o,

    // Cổng bộ nhớ slave: CPU đọc/ghi debug ROM/RAM
    input  logic        slv_req_i,
    input  logic        slv_we_i,
    input  logic [31:0] slv_addr_i,
    input  logic [ 3:0] slv_be_i,
    input  logic [31:0] slv_wdata_i,
    output logic        slv_gnt_o,
    output logic        slv_rvalid_o,
    output logic [31:0] slv_rdata_o,

    // Cổng SBA master: debugger đọc/ghi bộ nhớ hệ thống
    output logic        sba_req_o,
    output logic        sba_we_o,
    output logic [31:0] sba_addr_o,
    output logic [ 3:0] sba_be_o,
    output logic [31:0] sba_wdata_o,
    input  logic        sba_gnt_i,
    input  logic        sba_rvalid_i,
    input  logic [31:0] sba_rdata_i,
    input  logic        sba_err_i
);

  localparam int unsigned AbitsWidth = 7;  // dm_top dùng địa chỉ DMI 7 bit

  // hartinfo như các tích hợp Ibex/CVA6 của upstream: 2 thanh ghi scratch, vùng dữ liệu tại dm::DataAddr
  localparam dm::hartinfo_t HartInfo = '{
      zero1: 8'h0,
      nscratch: 4'd2,
      zero0: 3'h0,
      dataaccess: 1'b1,
      datasize: dm::DataCount,
      dataaddr: dm::DataAddr
  };

  // Nối sysdbg_dtm <-> dm_top
  logic                           dmi_req_valid_o;
  logic                           dmi_req_ready_i;
  logic          [AbitsWidth-1:0] dmi_req_addr_o;
  logic          [          31:0] dmi_req_data_o;
  logic          [           1:0] dmi_req_op_o;
  logic                           dmi_resp_valid_i;
  logic                           dmi_resp_ready_o;
  logic          [          31:0] dmi_resp_data_i;
  logic          [           1:0] dmi_resp_resp_i;
  logic                           dmi_rst_no;

  dm::dmi_req_t                   dmi_req;
  dm::dmi_resp_t                  dmi_resp;

  assign dmi_req = '{
          addr: dmi_req_addr_o,
          op: dm::dtm_op_e'(dmi_req_op_o),
          data: dmi_req_data_o
      };
  assign dmi_resp_data_i = dmi_resp.data;
  assign dmi_resp_resp_i = dmi_resp.resp;

  /*AUTOLOGIC*/

  /* sysdbg_dtm AUTO_TEMPLATE (
     .rst_ni(rst_por_ni),
  ); */
  sysdbg_dtm #(
      .AbitsWidth (AbitsWidth),
      .IdcodeValue(IdcodeValue),
      .IdleCycles (IdleCycles)
  ) u_dtm (  /*AUTOINST*/
      // Outputs
      .tdo_o   (tdo_o),
      .dmi_req_valid_o  (dmi_req_valid_o),
      .dmi_req_addr_o  (dmi_req_addr_o[AbitsWidth-1:0]),
      .dmi_req_data_o  (dmi_req_data_o[31:0]),
      .dmi_req_op_o  (dmi_req_op_o[1:0]),
      .dmi_resp_ready_o  (dmi_resp_ready_o),
      .dmi_rst_no   (dmi_rst_no),
      // Inputs
      .clk_tck_i   (clk_tck_i),
      .rst_tck_ni   (rst_tck_ni),
      .ir_i   (ir_i[4:0]),
      .capture_i   (capture_i),
      .shift_i   (shift_i),
      .update_i   (update_i),
      .tdi_i   (tdi_i),
      .clk_i   (clk_i),
      .rst_ni   (rst_por_ni),   // Templated
      .dmi_req_ready_i  (dmi_req_ready_i),
      .dmi_resp_valid_i  (dmi_resp_valid_i),
      .dmi_resp_data_i  (dmi_resp_data_i[31:0]),
      .dmi_resp_resp_i  (dmi_resp_resp_i[1:0])
  );

  // dm_top: mã vendor, nối tường minh (không có trong thư viện AUTO)
  logic [0:0] debug_req;
  logic       slv_rvalid_q;
  logic       sba_r_err;

  assign debug_req_o  = debug_req[0];
  assign slv_gnt_o    = 1'b1;
  assign slv_rvalid_o = slv_rvalid_q;
  assign sba_r_err    = sba_err_i;

  always_ff @(posedge clk_i or negedge rst_por_ni) begin : p_slv_rvalid
    if (!rst_por_ni) slv_rvalid_q <= 1'b0;
    else
      slv_rvalid_q <= slv_req_i;  // gnt luôn 1: mỗi yêu cầu được cấp ngay, trả lời sau 1 chu kỳ
  end

  dm_top #(
      .NrHarts      (1),
      .BusWidth     (32),
      .DmBaseAddress(DmBaseAddr)
  ) u_dm (
      .clk_i               (clk_i),
      .rst_ni              (rst_por_ni),
      .next_dm_addr_i      (32'h0),
      .testmode_i          (1'b0),
      .ndmreset_o          (ndmreset_o),
      .ndmreset_ack_i      (ndmreset_ack_i),
      .dmactive_o          (dmactive_o),
      .debug_req_o         (debug_req),
      .unavailable_i       (1'b0),
      .hartinfo_i          (HartInfo),
      .slave_req_i         (slv_req_i),
      .slave_we_i          (slv_we_i),
      .slave_addr_i        (slv_addr_i),
      .slave_be_i          (slv_be_i),
      .slave_wdata_i       (slv_wdata_i),
      .slave_rdata_o       (slv_rdata_o),
      .master_req_o        (sba_req_o),
      .master_add_o        (sba_addr_o),
      .master_we_o         (sba_we_o),
      .master_wdata_o      (sba_wdata_o),
      .master_be_o         (sba_be_o),
      .master_gnt_i        (sba_gnt_i),
      .master_r_valid_i    (sba_rvalid_i),
      .master_r_err_i      (sba_r_err),
      .master_r_other_err_i(1'b0),
      .master_r_rdata_i    (sba_rdata_i),
      .dmi_rst_ni          (dmi_rst_no),
      .dmi_req_valid_i     (dmi_req_valid_o),
      .dmi_req_ready_o     (dmi_req_ready_i),
      .dmi_req_i           (dmi_req),
      .dmi_resp_valid_o    (dmi_resp_valid_i),
      .dmi_resp_ready_i    (dmi_resp_ready_o),
      .dmi_resp_o          (dmi_resp)
  );

endmodule
