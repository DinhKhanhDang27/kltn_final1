// =============================================================================
// ibex_wrapper.sv — CPU Ibex (cấu hình small, D26) + hai cầu OBI→AXI (D84)
//
// Tham chiếu: ibex_wrapper_spec.md (BLK-IBEXW-001). Ibex là mã vendor nguyên vẹn (vendor/ibex), danh sách file sinh bởi
// util/vendor/ibex_filelist.py. Cổng lệnh (m0_*, chỉ đọc, AxProt 3'b100) và cổng dữ liệu (m1_*, AxProt 3'b000) là hai
// master AXI4 cho axi_xbar (M0, M1). Ngắt: irq_fast_i từ intmap, irq_software_i từ intmap, irq_timer_i từ TIMER (D91),
// irq_external_i = 0, irq_nm_i = 0. Debug: debug_req_i là đầu vào dự phòng (D79: debug qua cầu JTAG → AXI, nên top nối 0).
// Reset: rst_ni = rst_cpu_no của SYSCTRL (D87). Bộ nhớ icache và cổng checking của Ibex không dùng (cấu hình small).
// =============================================================================
module ibex_wrapper #(
    parameter int unsigned IdWidth = 4,
    parameter logic [31:0] HartId = 32'd0
) (
    input logic clk_i,
    input logic rst_ni,

    input logic [31:0] boot_addr_i,

    input logic        irq_software_i,
    input logic        irq_timer_i,
    input logic [14:0] irq_fast_i,
    input logic        debug_req_i,

    output logic core_sleep_o,
    output logic double_fault_seen_o,

    // ---- AXI4 master M0: nạp lệnh (chỉ đọc)
    output logic m0_awvalid_o,
    input logic m0_awready_i,
    output logic [IdWidth-1:0] m0_awid_o,
    output logic [31:0] m0_awaddr_o,
    output logic [7:0] m0_awlen_o,
    output logic [2:0] m0_awsize_o,
    output logic [1:0] m0_awburst_o,
    output logic [2:0] m0_awprot_o,
    output logic m0_wvalid_o,
    input logic m0_wready_i,
    output logic [31:0] m0_wdata_o,
    output logic [3:0] m0_wstrb_o,
    output logic m0_wlast_o,
    input logic m0_bvalid_i,
    output logic m0_bready_o,
    input logic [1:0] m0_bresp_i,
    output logic m0_arvalid_o,
    input logic m0_arready_i,
    output logic [IdWidth-1:0] m0_arid_o,
    output logic [31:0] m0_araddr_o,
    output logic [7:0] m0_arlen_o,
    output logic [2:0] m0_arsize_o,
    output logic [1:0] m0_arburst_o,
    output logic [2:0] m0_arprot_o,
    input logic m0_rvalid_i,
    output logic m0_rready_o,
    input logic [31:0] m0_rdata_i,
    input logic [1:0] m0_rresp_i,
    // ---- AXI4 master M1: dữ liệu
    output logic m1_awvalid_o,
    input logic m1_awready_i,
    output logic [IdWidth-1:0] m1_awid_o,
    output logic [31:0] m1_awaddr_o,
    output logic [7:0] m1_awlen_o,
    output logic [2:0] m1_awsize_o,
    output logic [1:0] m1_awburst_o,
    output logic [2:0] m1_awprot_o,
    output logic m1_wvalid_o,
    input logic m1_wready_i,
    output logic [31:0] m1_wdata_o,
    output logic [3:0] m1_wstrb_o,
    output logic m1_wlast_o,
    input logic m1_bvalid_i,
    output logic m1_bready_o,
    input logic [1:0] m1_bresp_i,
    output logic m1_arvalid_o,
    input logic m1_arready_i,
    output logic [IdWidth-1:0] m1_arid_o,
    output logic [31:0] m1_araddr_o,
    output logic [7:0] m1_arlen_o,
    output logic [2:0] m1_arsize_o,
    output logic [1:0] m1_arburst_o,
    output logic [2:0] m1_arprot_o,
    input logic m1_rvalid_i,
    output logic m1_rready_o,
    input logic [31:0] m1_rdata_i,
    input logic [1:0] m1_rresp_i
);

  import ibex_pkg::*;

  // ---- Cổng lệnh và dữ liệu OBI của Ibex
  logic instr_req, instr_gnt, instr_rvalid, instr_err;
  logic [31:0] instr_addr, instr_rdata;
  logic data_req, data_gnt, data_rvalid, data_we, data_err;
  logic [3:0] data_be;
  logic [31:0] data_addr, data_wdata, data_rdata;

  ibex_top #(
      .BaseIsa         (ibex_pkg::BaseIsaRV32I),
      .RV32E           (1'b0),
      .RV32M           (ibex_pkg::RV32MFast),
      .RV32B           (ibex_pkg::RV32BNone),
      .RV32ZC          (ibex_pkg::RV32Zca),
      .RegFile         (ibex_pkg::RegFileFF),
      .BranchTargetALU (1'b0),
      .WritebackStage  (1'b0),
      .ICache          (1'b0),
      .ICacheECC       (1'b0),
      .ICacheScramble  (1'b0),
      .BranchPredictor (1'b0),
      .DbgTriggerEn    (1'b0),
      .DbgHwBreakNum   (1),
      .SecureIbex      (1'b0),
      .PMPEnable       (1'b0),
      .PMPGranularity  (0),
      .PMPNumRegions   (4),
      .MHPMCounterNum  (0),
      .MHPMCounterWidth(40)
  ) u_ibex (
      .clk_i,
      .rst_ni,
      .test_en_i               (1'b0),
      .ram_cfg_icache_tag_i    ('0),
      .ram_cfg_icache_tag_o    (),
      .ram_cfg_icache_data_i   ('0),
      .ram_cfg_icache_data_o   (),
      .cheriot_enable_i        (ibex_pkg::IbexMuBiOff),
      .cheriot_enable_shadow_i (ibex_pkg::IbexMuBiOff),
      .cheriot_enable_cmp_i    (ibex_pkg::IbexMuBiOff),
      .hart_id_i               (HartId),
      .boot_addr_i             (boot_addr_i),
      .trvk_heap_base_addr_i   ('0),
      .instr_req_o             (instr_req),
      .instr_gnt_i             (instr_gnt),
      .instr_rvalid_i          (instr_rvalid),
      .instr_addr_o            (instr_addr),
      .instr_rdata_i           (instr_rdata),
      .instr_rdata_intg_i      ('0),
      .instr_err_i             (instr_err),
      .data_req_o              (data_req),
      .data_gnt_i              (data_gnt),
      .data_rvalid_i           (data_rvalid),
      .data_we_o               (data_we),
      .data_be_o               (data_be),
      .data_addr_o             (data_addr),
      .data_wdata_o            (data_wdata),
      .data_wdata_intg_o       (),
      .data_tag_o              (),
      .data_rdata_i            (data_rdata),
      .data_rdata_intg_i       ('0),
      .data_tag_i              (ibex_pkg::IbexMuBiOff),
      .data_err_i              (data_err),
      .trvk_revbm_req_o        (),
      .trvk_revbm_gnt_i        (1'b0),
      .trvk_revbm_rvalid_i     (1'b0),
      .trvk_revbm_addr_o       (),
      .trvk_revbm_rdata_i      ('0),
      .trvk_revbm_rdata_intg_i ('0),
      .trvk_revbm_err_i        (1'b0),
      .irq_software_i,
      .irq_timer_i,
      .irq_external_i          (1'b0),
      .irq_fast_i,
      .irq_nm_i                (1'b0),
      .scramble_key_valid_i    (1'b0),
      .scramble_key_i          ('0),
      .scramble_nonce_i        ('0),
      .scramble_req_o          (),
      .debug_req_i,
      .crash_dump_o            (),
      .double_fault_seen_o,
      .fetch_enable_i          (ibex_pkg::IbexMuBiOn),
      .mcounteren_writable_i   (ibex_pkg::IbexMuBiOff),
      .alert_minor_o           (),
      .alert_major_internal_o  (),
      .alert_major_bus_o       (),
      .core_sleep_o,
      .scan_rst_ni             (1'b1),
      .lockstep_cmp_en_o       (),
      .data_req_shadow_o       (),
      .data_we_shadow_o        (),
      .data_be_shadow_o        (),
      .data_addr_shadow_o      (),
      .data_wdata_shadow_o     (),
      .data_wdata_intg_shadow_o(),
      .instr_req_shadow_o      (),
      .instr_addr_shadow_o     (),
      .trvk_revbm_req_shadow_o (),
      .trvk_revbm_addr_shadow_o()
  );

  /* obi_axi_bridge AUTO_TEMPLATE u_instr_bridge (
       .m_\(.*\)_\([io]\) (m0_\1_\2[]),
       .req_i   (instr_req),
       .gnt_o   (instr_gnt),
       .addr_i  (instr_addr),
       .we_i    (1'b0),
       .be_i    (4'hf),
       .wdata_i (32'd0),
       .rvalid_o (instr_rvalid),
       .rdata_o (instr_rdata),
       .err_o   (instr_err),
     ); */
  obi_axi_bridge #(
      .IdWidth(IdWidth),
      .AxiId  ('0),
      .AxProt (3'b100)
  ) u_instr_bridge (
      /*AUTOINST*/
      // Outputs
      .gnt_o(instr_gnt),  // Templated
      .rvalid_o(instr_rvalid),  // Templated
      .rdata_o(instr_rdata),  // Templated
      .err_o(instr_err),  // Templated
      .m_awvalid_o(m0_awvalid_o),  // Templated
      .m_awid_o(m0_awid_o[IdWidth-1:0]),  // Templated
      .m_awaddr_o(m0_awaddr_o[31:0]),  // Templated
      .m_awlen_o(m0_awlen_o[7:0]),  // Templated
      .m_awsize_o(m0_awsize_o[2:0]),  // Templated
      .m_awburst_o(m0_awburst_o[1:0]),  // Templated
      .m_awprot_o(m0_awprot_o[2:0]),  // Templated
      .m_wvalid_o(m0_wvalid_o),  // Templated
      .m_wdata_o(m0_wdata_o[31:0]),  // Templated
      .m_wstrb_o(m0_wstrb_o[3:0]),  // Templated
      .m_wlast_o(m0_wlast_o),  // Templated
      .m_bready_o(m0_bready_o),  // Templated
      .m_arvalid_o(m0_arvalid_o),  // Templated
      .m_arid_o(m0_arid_o[IdWidth-1:0]),  // Templated
      .m_araddr_o(m0_araddr_o[31:0]),  // Templated
      .m_arlen_o(m0_arlen_o[7:0]),  // Templated
      .m_arsize_o(m0_arsize_o[2:0]),  // Templated
      .m_arburst_o(m0_arburst_o[1:0]),  // Templated
      .m_arprot_o(m0_arprot_o[2:0]),  // Templated
      .m_rready_o(m0_rready_o),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .req_i(instr_req),  // Templated
      .addr_i(instr_addr),  // Templated
      .we_i(1'b0),  // Templated
      .be_i(4'hf),  // Templated
      .wdata_i(32'd0),  // Templated
      .m_awready_i(m0_awready_i),  // Templated
      .m_wready_i(m0_wready_i),  // Templated
      .m_bvalid_i(m0_bvalid_i),  // Templated
      .m_bresp_i(m0_bresp_i[1:0]),  // Templated
      .m_arready_i(m0_arready_i),  // Templated
      .m_rvalid_i(m0_rvalid_i),  // Templated
      .m_rdata_i(m0_rdata_i[31:0]),  // Templated
      .m_rresp_i(m0_rresp_i[1:0])
  );  // Templated

  /* obi_axi_bridge AUTO_TEMPLATE u_data_bridge (
       .m_\(.*\)_\([io]\) (m1_\1_\2[]),
       .req_i   (data_req),
       .gnt_o   (data_gnt),
       .addr_i  (data_addr),
       .we_i    (data_we),
       .be_i    (data_be),
       .wdata_i (data_wdata),
       .rvalid_o (data_rvalid),
       .rdata_o (data_rdata),
       .err_o   (data_err),
     ); */
  obi_axi_bridge #(
      .IdWidth(IdWidth),
      .AxiId  ('0),
      .AxProt (3'b000)
  ) u_data_bridge (
      /*AUTOINST*/
      // Outputs
      .gnt_o(data_gnt),  // Templated
      .rvalid_o(data_rvalid),  // Templated
      .rdata_o(data_rdata),  // Templated
      .err_o(data_err),  // Templated
      .m_awvalid_o(m1_awvalid_o),  // Templated
      .m_awid_o(m1_awid_o[IdWidth-1:0]),  // Templated
      .m_awaddr_o(m1_awaddr_o[31:0]),  // Templated
      .m_awlen_o(m1_awlen_o[7:0]),  // Templated
      .m_awsize_o(m1_awsize_o[2:0]),  // Templated
      .m_awburst_o(m1_awburst_o[1:0]),  // Templated
      .m_awprot_o(m1_awprot_o[2:0]),  // Templated
      .m_wvalid_o(m1_wvalid_o),  // Templated
      .m_wdata_o(m1_wdata_o[31:0]),  // Templated
      .m_wstrb_o(m1_wstrb_o[3:0]),  // Templated
      .m_wlast_o(m1_wlast_o),  // Templated
      .m_bready_o(m1_bready_o),  // Templated
      .m_arvalid_o(m1_arvalid_o),  // Templated
      .m_arid_o(m1_arid_o[IdWidth-1:0]),  // Templated
      .m_araddr_o(m1_araddr_o[31:0]),  // Templated
      .m_arlen_o(m1_arlen_o[7:0]),  // Templated
      .m_arsize_o(m1_arsize_o[2:0]),  // Templated
      .m_arburst_o(m1_arburst_o[1:0]),  // Templated
      .m_arprot_o(m1_arprot_o[2:0]),  // Templated
      .m_rready_o(m1_rready_o),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_ni),
      .req_i(data_req),  // Templated
      .addr_i(data_addr),  // Templated
      .we_i(data_we),  // Templated
      .be_i(data_be),  // Templated
      .wdata_i(data_wdata),  // Templated
      .m_awready_i(m1_awready_i),  // Templated
      .m_wready_i(m1_wready_i),  // Templated
      .m_bvalid_i(m1_bvalid_i),  // Templated
      .m_bresp_i(m1_bresp_i[1:0]),  // Templated
      .m_arready_i(m1_arready_i),  // Templated
      .m_rvalid_i(m1_rvalid_i),  // Templated
      .m_rdata_i(m1_rdata_i[31:0]),  // Templated
      .m_rresp_i(m1_rresp_i[1:0])
  );  // Templated

endmodule
