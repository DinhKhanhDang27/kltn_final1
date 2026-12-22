// =============================================================================
// top_fpga.sv — SoC cho FPGA: Ibex + axi_interconnect + bộ nhớ + mạng APB + ngoại vi + cụm SHA-256 (D59, D78, D97)
//
// Tác giả: Phạm Chí Đạt. Lõi dùng chung cho mọi đích (D59); pad, PLL và chân board nằm ở chip_de0nano.
// Bản đồ địa chỉ (BLK-SOC-001): S0 ROM 0x0000_0000 · S1 SRAM 0x1000_0000 · S2 SDRAM 0x8000_0000 (chỗ giữ:
// axi_null_slave) · S3 vùng APB 0x4000_0000 (1 MB) · S4 thanh ghi DMA 0x5001_0000.
// Master: M0 Ibex lệnh · M1 Ibex dữ liệu · M2 DMA (chỉ đọc) · M3 cầu JTAG → AXI (sysdbg_dtm + dmi_axi, D109).
// Cổng jtag_*: giao diện quét di động (D59), nối tới bộ quét của board (sld_virtual_jtag ở chip_de0nano).
// Slot APB (4 KB): 0 UART · 1 GPIO · 2 TIMER · 3 SPI* · 4 SD* · 5 VGA* · 6 SYSCTRL · 7 sha256_cluster · 8 INTMAP
// (* chưa có IP: trả pslverr). Nguồn ngắt intmap: 0 UART · 1 GPIO · 2 TIMER · 5 SHA · 6 DMA.
// =============================================================================
module top_fpga #(
    parameter int unsigned RomWords = 4096,
    parameter string RomInit = "",
    parameter int unsigned SramWords = 16384,
    parameter int unsigned NumCores = 4,
    parameter int unsigned InFifoDepth = 1024,
    parameter int unsigned SocTarget = 0
) (
    input logic clk_i,
    input logic rst_por_ni,
    input logic pll_locked_i,
    input logic boot_sel_i,

    input  logic uart_rx_i,
    output logic uart_tx_o,

    input  logic [31:0] gpio_in_i,
    output logic [31:0] gpio_out_o,

    // Giao diện quét JTAG di động (miền jtag_tck_i), tới sysdbg_dtm
    input  logic       jtag_tck_i,
    input  logic       jtag_rst_ni,
    input  logic [4:0] jtag_ir_i,
    input  logic       jtag_capture_i,
    input  logic       jtag_shift_i,
    input  logic       jtag_update_i,
    input  logic       jtag_tdi_i,
    output logic       jtag_tdo_o,

    output logic core_sleep_o,
    output logic rst_sys_no_o
);

  import apb_pkg::*;

  localparam int unsigned NumMasters = 4;
  localparam int unsigned NumSlaves = 5;
  localparam int unsigned IdWidth = 4;
  localparam int unsigned SlvIdWidth = IdWidth + $clog2(NumMasters);
  localparam int unsigned NumApbSlots = 9;

  localparam int unsigned RomBytes = RomWords * 4;
  localparam int unsigned SramBytes = SramWords * 4;
  localparam logic [NumSlaves*32-1:0] SlaveBase = {
    32'h5001_0000,  // S4 DMA
    32'h4000_0000,  // S3 APB
    32'h8000_0000,  // S2 SDRAM
    32'h1000_0000,  // S1 SRAM
    32'h0000_0000  // S0 ROM
  };
  localparam logic [NumSlaves*32-1:0] SlaveMask = {
    32'h0000_FFFF,  // S4 64 KB
    32'h000F_FFFF,  // S3 1 MB
    32'h07FF_FFFF,  // S2 128 MB
    32'(SramBytes - 1),  // S1
    32'(RomBytes - 1)  // S0
  };

  if ((RomBytes & (RomBytes - 1)) != 0 || (SramBytes & (SramBytes - 1)) != 0) begin : g_bad_size
    $error("top_fpga: RomWords and SramWords must be powers of two");
  end

  // ---- Reset
  logic rst_sys_n, rst_cpu_n;
  logic wdt_rst;
  logic ndmreset;

  // ---- DMI giữa sysdbg_dtm và dmi_axi
  logic dmi_req_valid, dmi_req_ready;
  logic [ 6:0] dmi_req_addr;
  logic [31:0] dmi_req_data;
  logic [ 1:0] dmi_req_op;
  logic dmi_resp_valid, dmi_resp_ready;
  logic [31:0] dmi_resp_data;
  logic [1:0] dmi_resp_resp;

  // ---- Bus phía master (xs_*) và phía slave (xm_*) của axi_xbar
  logic [NumMasters-1:0] xs_awvalid;
  logic [NumMasters-1:0] xs_awready;
  logic [NumMasters-1:0][IdWidth-1:0] xs_awid;
  logic [NumMasters-1:0][31:0] xs_awaddr;
  logic [NumMasters-1:0][7:0] xs_awlen;
  logic [NumMasters-1:0][2:0] xs_awsize;
  logic [NumMasters-1:0][1:0] xs_awburst;
  logic [NumMasters-1:0] xs_awlock;
  logic [NumMasters-1:0][3:0] xs_awcache;
  logic [NumMasters-1:0][2:0] xs_awprot;
  logic [NumMasters-1:0] xs_wvalid;
  logic [NumMasters-1:0] xs_wready;
  logic [NumMasters-1:0][31:0] xs_wdata;
  logic [NumMasters-1:0][3:0] xs_wstrb;
  logic [NumMasters-1:0] xs_wlast;
  logic [NumMasters-1:0] xs_bvalid;
  logic [NumMasters-1:0] xs_bready;
  logic [NumMasters-1:0][IdWidth-1:0] xs_bid;
  logic [NumMasters-1:0][1:0] xs_bresp;
  logic [NumMasters-1:0] xs_arvalid;
  logic [NumMasters-1:0] xs_arready;
  logic [NumMasters-1:0][IdWidth-1:0] xs_arid;
  logic [NumMasters-1:0][31:0] xs_araddr;
  logic [NumMasters-1:0][7:0] xs_arlen;
  logic [NumMasters-1:0][2:0] xs_arsize;
  logic [NumMasters-1:0][1:0] xs_arburst;
  logic [NumMasters-1:0] xs_arlock;
  logic [NumMasters-1:0][3:0] xs_arcache;
  logic [NumMasters-1:0][2:0] xs_arprot;
  logic [NumMasters-1:0] xs_rvalid;
  logic [NumMasters-1:0] xs_rready;
  logic [NumMasters-1:0][IdWidth-1:0] xs_rid;
  logic [NumMasters-1:0][31:0] xs_rdata;
  logic [NumMasters-1:0][1:0] xs_rresp;
  logic [NumMasters-1:0] xs_rlast;
  logic [NumSlaves-1:0] xm_awvalid;
  logic [NumSlaves-1:0] xm_awready;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] xm_awid;
  logic [NumSlaves-1:0][31:0] xm_awaddr;
  logic [NumSlaves-1:0][7:0] xm_awlen;
  logic [NumSlaves-1:0][2:0] xm_awsize;
  logic [NumSlaves-1:0][1:0] xm_awburst;
  logic [NumSlaves-1:0] xm_awlock;
  logic [NumSlaves-1:0][3:0] xm_awcache;
  logic [NumSlaves-1:0][2:0] xm_awprot;
  logic [NumSlaves-1:0] xm_wvalid;
  logic [NumSlaves-1:0] xm_wready;
  logic [NumSlaves-1:0][31:0] xm_wdata;
  logic [NumSlaves-1:0][3:0] xm_wstrb;
  logic [NumSlaves-1:0] xm_wlast;
  logic [NumSlaves-1:0] xm_bvalid;
  logic [NumSlaves-1:0] xm_bready;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] xm_bid;
  logic [NumSlaves-1:0][1:0] xm_bresp;
  logic [NumSlaves-1:0] xm_arvalid;
  logic [NumSlaves-1:0] xm_arready;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] xm_arid;
  logic [NumSlaves-1:0][31:0] xm_araddr;
  logic [NumSlaves-1:0][7:0] xm_arlen;
  logic [NumSlaves-1:0][2:0] xm_arsize;
  logic [NumSlaves-1:0][1:0] xm_arburst;
  logic [NumSlaves-1:0] xm_arlock;
  logic [NumSlaves-1:0][3:0] xm_arcache;
  logic [NumSlaves-1:0][2:0] xm_arprot;
  logic [NumSlaves-1:0] xm_rvalid;
  logic [NumSlaves-1:0] xm_rready;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] xm_rid;
  logic [NumSlaves-1:0][31:0] xm_rdata;
  logic [NumSlaves-1:0][1:0] xm_rresp;
  logic [NumSlaves-1:0] xm_rlast;

  // ---- APB
  apb_req_t [NumApbSlots-1:0] apb_req;
  apb_rsp_t [NumApbSlots-1:0] apb_rsp;
  localparam apb_rsp_t ApbNoDev = '{pready: 1'b1, prdata: 32'h0, pslverr: 1'b1};

  // ---- Ngắt và các tín hiệu nối ngoại vi
  logic [14:0] irq_src, irq_fast;
  logic irq_software, irq_timer;
  logic irq_uart, irq_gpio, irq_timer_ev, irq_sha, irq_dma;
  logic [31:0] dma_araddr;
  logic [ 7:0] dma_arlen;
  logic dma_arvalid, dma_rready;
  logic msg_tvalid, msg_tready, msg_tlast;
  logic [31:0] msg_tdata;
  logic [ 3:0] msg_tkeep;
  logic [52:0] msg_tuser;

  assign rst_sys_no_o = rst_sys_n;

  // ===========================================================================
  // Master M0/M1: Ibex + hai cầu OBI → AXI
  // ===========================================================================
  /* ibex_wrapper AUTO_TEMPLATE (
       .m0_\(.*\)_[io] (xs_\1[0]),
       .m1_\(.*\)_[io] (xs_\1[1]),
       .rst_ni (rst_cpu_n),
       .irq_software_i (irq_software),
       .irq_timer_i (irq_timer),
       .irq_fast_i (irq_fast),
       .debug_req_i (1'b0),
       .boot_addr_i (32'h0000_0000),
       .core_sleep_o (core_sleep_o),
       .double_fault_seen_o (),
     ); */
  ibex_wrapper #(
      .IdWidth(IdWidth)
  ) u_ibex (
      /*AUTOINST*/
      // Outputs
      .core_sleep_o  (core_sleep_o),   // Templated
      .double_fault_seen_o (),    // Templated
      .m0_awvalid_o  (xs_awvalid[0]),  // Templated
      .m0_awid_o   (xs_awid[0]),   // Templated
      .m0_awaddr_o  (xs_awaddr[0]),   // Templated
      .m0_awlen_o   (xs_awlen[0]),   // Templated
      .m0_awsize_o  (xs_awsize[0]),   // Templated
      .m0_awburst_o  (xs_awburst[0]),  // Templated
      .m0_awprot_o  (xs_awprot[0]),   // Templated
      .m0_wvalid_o  (xs_wvalid[0]),   // Templated
      .m0_wdata_o   (xs_wdata[0]),   // Templated
      .m0_wstrb_o   (xs_wstrb[0]),   // Templated
      .m0_wlast_o   (xs_wlast[0]),   // Templated
      .m0_bready_o  (xs_bready[0]),   // Templated
      .m0_arvalid_o  (xs_arvalid[0]),  // Templated
      .m0_arid_o   (xs_arid[0]),   // Templated
      .m0_araddr_o  (xs_araddr[0]),   // Templated
      .m0_arlen_o   (xs_arlen[0]),   // Templated
      .m0_arsize_o  (xs_arsize[0]),   // Templated
      .m0_arburst_o  (xs_arburst[0]),  // Templated
      .m0_arprot_o  (xs_arprot[0]),   // Templated
      .m0_rready_o  (xs_rready[0]),   // Templated
      .m1_awvalid_o  (xs_awvalid[1]),  // Templated
      .m1_awid_o   (xs_awid[1]),   // Templated
      .m1_awaddr_o  (xs_awaddr[1]),   // Templated
      .m1_awlen_o   (xs_awlen[1]),   // Templated
      .m1_awsize_o  (xs_awsize[1]),   // Templated
      .m1_awburst_o  (xs_awburst[1]),  // Templated
      .m1_awprot_o  (xs_awprot[1]),   // Templated
      .m1_wvalid_o  (xs_wvalid[1]),   // Templated
      .m1_wdata_o   (xs_wdata[1]),   // Templated
      .m1_wstrb_o   (xs_wstrb[1]),   // Templated
      .m1_wlast_o   (xs_wlast[1]),   // Templated
      .m1_bready_o  (xs_bready[1]),   // Templated
      .m1_arvalid_o  (xs_arvalid[1]),  // Templated
      .m1_arid_o   (xs_arid[1]),   // Templated
      .m1_araddr_o  (xs_araddr[1]),   // Templated
      .m1_arlen_o   (xs_arlen[1]),   // Templated
      .m1_arsize_o  (xs_arsize[1]),   // Templated
      .m1_arburst_o  (xs_arburst[1]),  // Templated
      .m1_arprot_o  (xs_arprot[1]),   // Templated
      .m1_rready_o  (xs_rready[1]),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_cpu_n),   // Templated
      .boot_addr_i  (32'h0000_0000),  // Templated
      .irq_software_i  (irq_software),   // Templated
      .irq_timer_i  (irq_timer),   // Templated
      .irq_fast_i   (irq_fast),   // Templated
      .debug_req_i  (1'b0),    // Templated
      .m0_awready_i  (xs_awready[0]),  // Templated
      .m0_wready_i  (xs_wready[0]),   // Templated
      .m0_bvalid_i  (xs_bvalid[0]),   // Templated
      .m0_bresp_i   (xs_bresp[0]),   // Templated
      .m0_arready_i  (xs_arready[0]),  // Templated
      .m0_rvalid_i  (xs_rvalid[0]),   // Templated
      .m0_rdata_i   (xs_rdata[0]),   // Templated
      .m0_rresp_i   (xs_rresp[0]),   // Templated
      .m1_awready_i  (xs_awready[1]),  // Templated
      .m1_wready_i  (xs_wready[1]),   // Templated
      .m1_bvalid_i  (xs_bvalid[1]),   // Templated
      .m1_bresp_i   (xs_bresp[1]),   // Templated
      .m1_arready_i  (xs_arready[1]),  // Templated
      .m1_rvalid_i  (xs_rvalid[1]),   // Templated
      .m1_rdata_i   (xs_rdata[1]),   // Templated
      .m1_rresp_i   (xs_rresp[1])
  );  // Templated

  // Ibex không có AxLOCK/AxCACHE
  assign xs_awlock[1:0] = 2'b00;
  assign xs_arlock[1:0] = 2'b00;
  assign xs_awcache[0]  = 4'h0;
  assign xs_awcache[1]  = 4'h0;
  assign xs_arcache[0]  = 4'h0;
  assign xs_arcache[1]  = 4'h0;

  // ===========================================================================
  // Master M2: DMA (chỉ kênh đọc); M3 dự trữ
  // ===========================================================================
  assign xs_awvalid[2]  = 1'b0;
  assign xs_awid[2]     = '0;
  assign xs_awaddr[2]   = '0;
  assign xs_awlen[2]    = '0;
  assign xs_awsize[2]   = 3'd2;
  assign xs_awburst[2]  = 2'b01;
  assign xs_awlock[2]   = 1'b0;
  assign xs_awcache[2]  = 4'h0;
  assign xs_awprot[2]   = 3'b000;
  assign xs_wvalid[2]   = 1'b0;
  assign xs_wdata[2]    = '0;
  assign xs_wstrb[2]    = '0;
  assign xs_wlast[2]    = 1'b0;
  assign xs_bready[2]   = 1'b1;
  assign xs_arvalid[2]  = dma_arvalid;
  assign xs_arid[2]     = '0;
  assign xs_araddr[2]   = dma_araddr;
  assign xs_arlen[2]    = dma_arlen;
  assign xs_arsize[2]   = 3'd2;
  assign xs_arburst[2]  = 2'b01;
  assign xs_arlock[2]   = 1'b0;
  assign xs_arcache[2]  = 4'h0;
  assign xs_arprot[2]   = 3'b000;
  assign xs_rready[2]   = dma_rready;

  // ===========================================================================
  // Master M3: cầu JTAG → AXI (D80, D109). DTM và cầu ở miền rst_por (sống qua ndmreset).
  // ===========================================================================
  /* sysdbg_dtm AUTO_TEMPLATE (
       .clk_tck_i (jtag_tck_i),
       .rst_tck_ni (jtag_rst_ni),
       .\(ir\|capture\|shift\|update\|tdi\)_i (jtag_\1_i),
       .tdo_o (jtag_tdo_o),
       .rst_ni (rst_por_ni),
       .dmi_rst_no (),
       .dmi_\(.*\)_[io] (dmi_\1),
     ); */
  sysdbg_dtm #(
      .AbitsWidth(7)
  ) u_dtm (
      /*AUTOINST*/
      // Outputs
      .tdo_o   (jtag_tdo_o),   // Templated
      .dmi_req_valid_o  (dmi_req_valid),  // Templated
      .dmi_req_addr_o  (dmi_req_addr),   // Templated
      .dmi_req_data_o  (dmi_req_data),   // Templated
      .dmi_req_op_o  (dmi_req_op),   // Templated
      .dmi_resp_ready_o  (dmi_resp_ready),  // Templated
      .dmi_rst_no   (),    // Templated
      // Inputs
      .clk_tck_i   (jtag_tck_i),   // Templated
      .rst_tck_ni   (jtag_rst_ni),   // Templated
      .ir_i   (jtag_ir_i),   // Templated
      .capture_i   (jtag_capture_i),  // Templated
      .shift_i   (jtag_shift_i),   // Templated
      .update_i   (jtag_update_i),  // Templated
      .tdi_i   (jtag_tdi_i),   // Templated
      .clk_i   (clk_i),
      .rst_ni   (rst_por_ni),   // Templated
      .dmi_req_ready_i  (dmi_req_ready),  // Templated
      .dmi_resp_valid_i  (dmi_resp_valid),  // Templated
      .dmi_resp_data_i  (dmi_resp_data),  // Templated
      .dmi_resp_resp_i  (dmi_resp_resp)
  );  // Templated

  /* dmi_axi AUTO_TEMPLATE (
       .rst_ni (rst_por_ni),
       .rst_sys_ni (rst_sys_n),
       .ndmreset_o (ndmreset),
       .dmi_\(.*\)_[io] (dmi_\1),
       .m_\(.*\)_[io] (xs_\1[3]),
     ); */
  dmi_axi #(
      .IdWidth(IdWidth),
      .AbitsWidth(7)
  ) u_dmi_axi (
      /*AUTOINST*/
      // Outputs
      .dmi_req_ready_o  (dmi_req_ready),  // Templated
      .dmi_resp_valid_o (dmi_resp_valid),  // Templated
      .dmi_resp_data_o  (dmi_resp_data),  // Templated
      .dmi_resp_resp_o  (dmi_resp_resp),  // Templated
      .ndmreset_o  (ndmreset),   // Templated
      .m_awvalid_o  (xs_awvalid[3]),  // Templated
      .m_awid_o  (xs_awid[3]),   // Templated
      .m_awaddr_o  (xs_awaddr[3]),   // Templated
      .m_awlen_o  (xs_awlen[3]),   // Templated
      .m_awsize_o  (xs_awsize[3]),   // Templated
      .m_awburst_o  (xs_awburst[3]),  // Templated
      .m_awprot_o  (xs_awprot[3]),   // Templated
      .m_wvalid_o  (xs_wvalid[3]),   // Templated
      .m_wdata_o  (xs_wdata[3]),   // Templated
      .m_wstrb_o  (xs_wstrb[3]),   // Templated
      .m_wlast_o  (xs_wlast[3]),   // Templated
      .m_bready_o  (xs_bready[3]),   // Templated
      .m_arvalid_o  (xs_arvalid[3]),  // Templated
      .m_arid_o  (xs_arid[3]),   // Templated
      .m_araddr_o  (xs_araddr[3]),   // Templated
      .m_arlen_o  (xs_arlen[3]),   // Templated
      .m_arsize_o  (xs_arsize[3]),   // Templated
      .m_arburst_o  (xs_arburst[3]),  // Templated
      .m_arprot_o  (xs_arprot[3]),   // Templated
      .m_rready_o  (xs_rready[3]),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_por_ni),   // Templated
      .rst_sys_ni  (rst_sys_n),   // Templated
      .dmi_req_valid_i  (dmi_req_valid),  // Templated
      .dmi_req_addr_i  (dmi_req_addr),   // Templated
      .dmi_req_data_i  (dmi_req_data),   // Templated
      .dmi_req_op_i  (dmi_req_op),   // Templated
      .dmi_resp_ready_i (dmi_resp_ready),  // Templated
      .m_awready_i  (xs_awready[3]),  // Templated
      .m_wready_i  (xs_wready[3]),   // Templated
      .m_bvalid_i  (xs_bvalid[3]),   // Templated
      .m_bresp_i  (xs_bresp[3]),   // Templated
      .m_arready_i  (xs_arready[3]),  // Templated
      .m_rvalid_i  (xs_rvalid[3]),   // Templated
      .m_rdata_i  (xs_rdata[3]),   // Templated
      .m_rresp_i  (xs_rresp[3])
  );  // Templated

  assign xs_awlock[3]  = 1'b0;
  assign xs_awcache[3] = 4'h0;
  assign xs_arlock[3]  = 1'b0;
  assign xs_arcache[3] = 4'h0;

  // ===========================================================================
  // axi_interconnect: axi_xbar với bản đồ địa chỉ của SoC
  // ===========================================================================
  /* axi_xbar AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xs_\1),
       .m_\(.*\)_[io] (xm_\1),
       .rst_ni (rst_sys_n),
     ); */
  axi_xbar #(
      .NumMasters(NumMasters),
      .NumSlaves(NumSlaves),
      .IdWidth(IdWidth),
      .BurstEn(1'b1),
      .MaxOutstanding(4),
      .SlaveBase(SlaveBase),
      .SlaveMask(SlaveMask)
  ) u_xbar (
      /*AUTOINST*/
      // Outputs
      .s_awready_o  (xs_awready),   // Templated
      .s_wready_o   (xs_wready),   // Templated
      .s_bvalid_o   (xs_bvalid),   // Templated
      .s_bid_o   (xs_bid),   // Templated
      .s_bresp_o   (xs_bresp),   // Templated
      .s_arready_o  (xs_arready),   // Templated
      .s_rvalid_o   (xs_rvalid),   // Templated
      .s_rid_o   (xs_rid),   // Templated
      .s_rdata_o   (xs_rdata),   // Templated
      .s_rresp_o   (xs_rresp),   // Templated
      .s_rlast_o   (xs_rlast),   // Templated
      .m_awvalid_o  (xm_awvalid),   // Templated
      .m_awid_o   (xm_awid),   // Templated
      .m_awaddr_o   (xm_awaddr),   // Templated
      .m_awlen_o   (xm_awlen),   // Templated
      .m_awsize_o   (xm_awsize),   // Templated
      .m_awburst_o  (xm_awburst),   // Templated
      .m_awlock_o   (xm_awlock),   // Templated
      .m_awcache_o  (xm_awcache),   // Templated
      .m_awprot_o   (xm_awprot),   // Templated
      .m_wvalid_o   (xm_wvalid),   // Templated
      .m_wdata_o   (xm_wdata),   // Templated
      .m_wstrb_o   (xm_wstrb),   // Templated
      .m_wlast_o   (xm_wlast),   // Templated
      .m_bready_o   (xm_bready),   // Templated
      .m_arvalid_o  (xm_arvalid),   // Templated
      .m_arid_o   (xm_arid),   // Templated
      .m_araddr_o   (xm_araddr),   // Templated
      .m_arlen_o   (xm_arlen),   // Templated
      .m_arsize_o   (xm_arsize),   // Templated
      .m_arburst_o  (xm_arburst),   // Templated
      .m_arlock_o   (xm_arlock),   // Templated
      .m_arcache_o  (xm_arcache),   // Templated
      .m_arprot_o   (xm_arprot),   // Templated
      .m_rready_o   (xm_rready),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .s_awvalid_i  (xs_awvalid),   // Templated
      .s_awid_i   (xs_awid),   // Templated
      .s_awaddr_i   (xs_awaddr),   // Templated
      .s_awlen_i   (xs_awlen),   // Templated
      .s_awsize_i   (xs_awsize),   // Templated
      .s_awburst_i  (xs_awburst),   // Templated
      .s_awlock_i   (xs_awlock),   // Templated
      .s_awcache_i  (xs_awcache),   // Templated
      .s_awprot_i   (xs_awprot),   // Templated
      .s_wvalid_i   (xs_wvalid),   // Templated
      .s_wdata_i   (xs_wdata),   // Templated
      .s_wstrb_i   (xs_wstrb),   // Templated
      .s_wlast_i   (xs_wlast),   // Templated
      .s_bready_i   (xs_bready),   // Templated
      .s_arvalid_i  (xs_arvalid),   // Templated
      .s_arid_i   (xs_arid),   // Templated
      .s_araddr_i   (xs_araddr),   // Templated
      .s_arlen_i   (xs_arlen),   // Templated
      .s_arsize_i   (xs_arsize),   // Templated
      .s_arburst_i  (xs_arburst),   // Templated
      .s_arlock_i   (xs_arlock),   // Templated
      .s_arcache_i  (xs_arcache),   // Templated
      .s_arprot_i   (xs_arprot),   // Templated
      .s_rready_i   (xs_rready),   // Templated
      .m_awready_i  (xm_awready),   // Templated
      .m_wready_i   (xm_wready),   // Templated
      .m_bvalid_i   (xm_bvalid),   // Templated
      .m_bid_i   (xm_bid),   // Templated
      .m_bresp_i   (xm_bresp),   // Templated
      .m_arready_i  (xm_arready),   // Templated
      .m_rvalid_i   (xm_rvalid),   // Templated
      .m_rid_i   (xm_rid),   // Templated
      .m_rdata_i   (xm_rdata),   // Templated
      .m_rresp_i   (xm_rresp),   // Templated
      .m_rlast_i   (xm_rlast)
  );  // Templated

  // ===========================================================================
  // Slave S0 ROM, S1 SRAM
  // ===========================================================================
  /* axi_mem AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xm_\1[0]),
       .rst_ni (rst_sys_n),
     ); */
  axi_mem #(
      .DepthWords(RomWords),
      .IdWidth(SlvIdWidth),
      .ReadOnly(1'b1),
      .InitFile(RomInit)
  ) u_rom (
      /*AUTOINST*/
      // Outputs
      .s_awready_o   (xm_awready[0]),  // Templated
      .s_wready_o   (xm_wready[0]),   // Templated
      .s_bvalid_o   (xm_bvalid[0]),   // Templated
      .s_bid_o   (xm_bid[0]),   // Templated
      .s_bresp_o   (xm_bresp[0]),   // Templated
      .s_arready_o   (xm_arready[0]),  // Templated
      .s_rvalid_o   (xm_rvalid[0]),   // Templated
      .s_rid_o   (xm_rid[0]),   // Templated
      .s_rdata_o   (xm_rdata[0]),   // Templated
      .s_rresp_o   (xm_rresp[0]),   // Templated
      .s_rlast_o   (xm_rlast[0]),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .s_awvalid_i   (xm_awvalid[0]),  // Templated
      .s_awid_i   (xm_awid[0]),   // Templated
      .s_awaddr_i   (xm_awaddr[0]),   // Templated
      .s_awlen_i   (xm_awlen[0]),   // Templated
      .s_awsize_i   (xm_awsize[0]),   // Templated
      .s_awburst_i   (xm_awburst[0]),  // Templated
      .s_awlock_i   (xm_awlock[0]),   // Templated
      .s_awcache_i   (xm_awcache[0]),  // Templated
      .s_awprot_i   (xm_awprot[0]),   // Templated
      .s_wvalid_i   (xm_wvalid[0]),   // Templated
      .s_wdata_i   (xm_wdata[0]),   // Templated
      .s_wstrb_i   (xm_wstrb[0]),   // Templated
      .s_wlast_i   (xm_wlast[0]),   // Templated
      .s_bready_i   (xm_bready[0]),   // Templated
      .s_arvalid_i   (xm_arvalid[0]),  // Templated
      .s_arid_i   (xm_arid[0]),   // Templated
      .s_araddr_i   (xm_araddr[0]),   // Templated
      .s_arlen_i   (xm_arlen[0]),   // Templated
      .s_arsize_i   (xm_arsize[0]),   // Templated
      .s_arburst_i   (xm_arburst[0]),  // Templated
      .s_arlock_i   (xm_arlock[0]),   // Templated
      .s_arcache_i   (xm_arcache[0]),  // Templated
      .s_arprot_i   (xm_arprot[0]),   // Templated
      .s_rready_i   (xm_rready[0])
  );  // Templated

  /* axi_mem AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xm_\1[1]),
       .rst_ni (rst_sys_n),
     ); */
  axi_mem #(
      .DepthWords(SramWords),
      .IdWidth(SlvIdWidth),
      .ReadOnly(1'b0),
      .InitFile("")
  ) u_sram (
      /*AUTOINST*/
      // Outputs
      .s_awready_o  (xm_awready[1]),  // Templated
      .s_wready_o   (xm_wready[1]),   // Templated
      .s_bvalid_o   (xm_bvalid[1]),   // Templated
      .s_bid_o   (xm_bid[1]),   // Templated
      .s_bresp_o   (xm_bresp[1]),   // Templated
      .s_arready_o  (xm_arready[1]),  // Templated
      .s_rvalid_o   (xm_rvalid[1]),   // Templated
      .s_rid_o   (xm_rid[1]),   // Templated
      .s_rdata_o   (xm_rdata[1]),   // Templated
      .s_rresp_o   (xm_rresp[1]),   // Templated
      .s_rlast_o   (xm_rlast[1]),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .s_awvalid_i  (xm_awvalid[1]),  // Templated
      .s_awid_i   (xm_awid[1]),   // Templated
      .s_awaddr_i   (xm_awaddr[1]),   // Templated
      .s_awlen_i   (xm_awlen[1]),   // Templated
      .s_awsize_i   (xm_awsize[1]),   // Templated
      .s_awburst_i  (xm_awburst[1]),  // Templated
      .s_awlock_i   (xm_awlock[1]),   // Templated
      .s_awcache_i  (xm_awcache[1]),  // Templated
      .s_awprot_i   (xm_awprot[1]),   // Templated
      .s_wvalid_i   (xm_wvalid[1]),   // Templated
      .s_wdata_i   (xm_wdata[1]),   // Templated
      .s_wstrb_i   (xm_wstrb[1]),   // Templated
      .s_wlast_i   (xm_wlast[1]),   // Templated
      .s_bready_i   (xm_bready[1]),   // Templated
      .s_arvalid_i  (xm_arvalid[1]),  // Templated
      .s_arid_i   (xm_arid[1]),   // Templated
      .s_araddr_i   (xm_araddr[1]),   // Templated
      .s_arlen_i   (xm_arlen[1]),   // Templated
      .s_arsize_i   (xm_arsize[1]),   // Templated
      .s_arburst_i  (xm_arburst[1]),  // Templated
      .s_arlock_i   (xm_arlock[1]),   // Templated
      .s_arcache_i  (xm_arcache[1]),  // Templated
      .s_arprot_i   (xm_arprot[1]),   // Templated
      .s_rready_i   (xm_rready[1])
  );  // Templated

  // ===========================================================================
  // Slave S2: SDRAM (chỗ giữ), S3: mạng APB, S4: thanh ghi DMA
  // ===========================================================================
  /* axi_null_slave AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xm_\1[2]),
       .rst_ni (rst_sys_n),
     ); */
  axi_null_slave #(
      .IdWidth(SlvIdWidth)
  ) u_sdram_null (
      /*AUTOINST*/
      // Outputs
      .s_awready_o(xm_awready[2]),  // Templated
      .s_wready_o(xm_wready[2]),  // Templated
      .s_bvalid_o(xm_bvalid[2]),  // Templated
      .s_bid_o(xm_bid[2]),  // Templated
      .s_bresp_o(xm_bresp[2]),  // Templated
      .s_arready_o(xm_arready[2]),  // Templated
      .s_rvalid_o(xm_rvalid[2]),  // Templated
      .s_rid_o(xm_rid[2]),  // Templated
      .s_rdata_o(xm_rdata[2]),  // Templated
      .s_rresp_o(xm_rresp[2]),  // Templated
      .s_rlast_o(xm_rlast[2]),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_sys_n),  // Templated
      .s_awvalid_i(xm_awvalid[2]),  // Templated
      .s_awid_i(xm_awid[2]),  // Templated
      .s_wvalid_i(xm_wvalid[2]),  // Templated
      .s_wlast_i(xm_wlast[2]),  // Templated
      .s_bready_i(xm_bready[2]),  // Templated
      .s_arvalid_i(xm_arvalid[2]),  // Templated
      .s_arid_i(xm_arid[2]),  // Templated
      .s_arlen_i(xm_arlen[2]),  // Templated
      .s_rready_i(xm_rready[2])
  );  // Templated

  /* apb_interconnect_wrapper AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xm_\1[3]),
       .rst_ni (rst_sys_n),
       .apb_req_o (apb_req),
       .apb_rsp_i (apb_rsp),
     ); */
  apb_interconnect_wrapper #(
      .IdWidth (SlvIdWidth),
      .NumSlots(NumApbSlots)
  ) u_apb (
      /*AUTOINST*/
      // Outputs
      .s_awready_o   (xm_awready[3]),  // Templated
      .s_wready_o   (xm_wready[3]),   // Templated
      .s_bvalid_o   (xm_bvalid[3]),   // Templated
      .s_bid_o   (xm_bid[3]),   // Templated
      .s_bresp_o   (xm_bresp[3]),   // Templated
      .s_arready_o   (xm_arready[3]),  // Templated
      .s_rvalid_o   (xm_rvalid[3]),   // Templated
      .s_rid_o   (xm_rid[3]),   // Templated
      .s_rdata_o   (xm_rdata[3]),   // Templated
      .s_rresp_o   (xm_rresp[3]),   // Templated
      .s_rlast_o   (xm_rlast[3]),   // Templated
      .apb_req_o   (apb_req),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .s_awvalid_i   (xm_awvalid[3]),  // Templated
      .s_awid_i   (xm_awid[3]),   // Templated
      .s_awaddr_i   (xm_awaddr[3]),   // Templated
      .s_awlen_i   (xm_awlen[3]),   // Templated
      .s_awprot_i   (xm_awprot[3]),   // Templated
      .s_wvalid_i   (xm_wvalid[3]),   // Templated
      .s_wdata_i   (xm_wdata[3]),   // Templated
      .s_wstrb_i   (xm_wstrb[3]),   // Templated
      .s_wlast_i   (xm_wlast[3]),   // Templated
      .s_bready_i   (xm_bready[3]),   // Templated
      .s_arvalid_i   (xm_arvalid[3]),  // Templated
      .s_arid_i   (xm_arid[3]),   // Templated
      .s_araddr_i   (xm_araddr[3]),   // Templated
      .s_arlen_i   (xm_arlen[3]),   // Templated
      .s_arprot_i   (xm_arprot[3]),   // Templated
      .s_rready_i   (xm_rready[3]),   // Templated
      .apb_rsp_i   (apb_rsp)
  );  // Templated

  /* dma AUTO_TEMPLATE (
       .s_\(.*\)_[io] (xm_\1[4]),
       .rst_ni (rst_sys_n),
       .m_arvalid_o (dma_arvalid),
       .m_arready_i (xs_arready[2]),
       .m_araddr_o (dma_araddr),
       .m_arlen_o (dma_arlen),
       .m_rvalid_i (xs_rvalid[2]),
       .m_rready_o (dma_rready),
       .m_rdata_i (xs_rdata[2]),
       .m_rresp_i (xs_rresp[2]),
       .m_rlast_i (xs_rlast[2]),
       .msg_\(.*\)_[io] (msg_\1),
       .irq_o (irq_dma),
     ); */
  dma #(
      .DmaMaxBurst(16),
      .IdWidth(SlvIdWidth)
  ) u_dma (
      /*AUTOINST*/
      // Outputs
      .s_awready_o   (xm_awready[4]),  // Templated
      .s_wready_o   (xm_wready[4]),   // Templated
      .s_bvalid_o   (xm_bvalid[4]),   // Templated
      .s_bid_o   (xm_bid[4]),   // Templated
      .s_bresp_o   (xm_bresp[4]),   // Templated
      .s_arready_o   (xm_arready[4]),  // Templated
      .s_rvalid_o   (xm_rvalid[4]),   // Templated
      .s_rid_o   (xm_rid[4]),   // Templated
      .s_rdata_o   (xm_rdata[4]),   // Templated
      .s_rresp_o   (xm_rresp[4]),   // Templated
      .s_rlast_o   (xm_rlast[4]),   // Templated
      .m_arvalid_o   (dma_arvalid),   // Templated
      .m_araddr_o   (dma_araddr),   // Templated
      .m_arlen_o   (dma_arlen),   // Templated
      .m_rready_o   (dma_rready),   // Templated
      .msg_tvalid_o  (msg_tvalid),   // Templated
      .msg_tdata_o   (msg_tdata),   // Templated
      .msg_tkeep_o   (msg_tkeep),   // Templated
      .msg_tlast_o   (msg_tlast),   // Templated
      .msg_tuser_o   (msg_tuser),   // Templated
      .irq_o   (irq_dma),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .s_awvalid_i   (xm_awvalid[4]),  // Templated
      .s_awid_i   (xm_awid[4]),   // Templated
      .s_awaddr_i   (xm_awaddr[4]),   // Templated
      .s_awlen_i   (xm_awlen[4]),   // Templated
      .s_awprot_i   (xm_awprot[4]),   // Templated
      .s_wvalid_i   (xm_wvalid[4]),   // Templated
      .s_wdata_i   (xm_wdata[4]),   // Templated
      .s_wstrb_i   (xm_wstrb[4]),   // Templated
      .s_wlast_i   (xm_wlast[4]),   // Templated
      .s_bready_i   (xm_bready[4]),   // Templated
      .s_arvalid_i   (xm_arvalid[4]),  // Templated
      .s_arid_i   (xm_arid[4]),   // Templated
      .s_araddr_i   (xm_araddr[4]),   // Templated
      .s_arlen_i   (xm_arlen[4]),   // Templated
      .s_arprot_i   (xm_arprot[4]),   // Templated
      .s_rready_i   (xm_rready[4]),   // Templated
      .m_arready_i   (xs_arready[2]),  // Templated
      .m_rvalid_i   (xs_rvalid[2]),   // Templated
      .m_rdata_i   (xs_rdata[2]),   // Templated
      .m_rresp_i   (xs_rresp[2]),   // Templated
      .m_rlast_i   (xs_rlast[2]),   // Templated
      .msg_tready_i  (msg_tready)
  );  // Templated

  // ===========================================================================
  // Ngoại vi APB
  // ===========================================================================
  /* uart AUTO_TEMPLATE (
       .apb_req_i (apb_req[0]),
       .apb_rsp_o (apb_rsp[0]),
       .rst_ni (rst_sys_n),
       .irq_o (irq_uart),
     ); */
  uart u_uart (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o  (apb_rsp[0]),   // Templated
      .uart_tx_o  (uart_tx_o),
      .irq_o   (irq_uart),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .apb_req_i  (apb_req[0]),   // Templated
      .uart_rx_i  (uart_rx_i)
  );

  /* gpio AUTO_TEMPLATE (
       .apb_req_i (apb_req[1]),
       .apb_rsp_o (apb_rsp[1]),
       .rst_ni (rst_sys_n),
       .gpio_in_i (gpio_in_i),
       .gpio_out_o (gpio_out_o),
       .irq_o (irq_gpio),
     ); */
  gpio u_gpio (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o  (apb_rsp[1]),   // Templated
      .gpio_out_o  (gpio_out_o),   // Templated
      .irq_o   (irq_gpio),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .apb_req_i  (apb_req[1]),   // Templated
      .gpio_in_i  (gpio_in_i)
  );  // Templated

  /* timer AUTO_TEMPLATE (
       .apb_req_i (apb_req[2]),
       .apb_rsp_o (apb_rsp[2]),
       .rst_ni (rst_sys_n),
       .wdt_pause_i (1'b0),
       .wdt_rst_o (wdt_rst),
       .irq_o (irq_timer_ev),
       .irq_timer_o (irq_timer),
     ); */
  timer u_timer (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o  (apb_rsp[2]),   // Templated
      .wdt_rst_o  (wdt_rst),   // Templated
      .irq_o   (irq_timer_ev),   // Templated
      .irq_timer_o  (irq_timer),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni  (rst_sys_n),   // Templated
      .apb_req_i  (apb_req[2]),   // Templated
      .wdt_pause_i  (1'b0)
  );  // Templated

  assign apb_rsp[3] = ApbNoDev;  // SPI0 (chưa có)
  assign apb_rsp[4] = ApbNoDev;  // SD host (chưa có)
  assign apb_rsp[5] = ApbNoDev;  // VGA (chưa có)

  /* sysctrl AUTO_TEMPLATE (
       .apb_req_i (apb_req[6]),
       .apb_rsp_o (apb_rsp[6]),
       .wdt_rst_i (wdt_rst),
       .ndmreset_i (ndmreset),
       .rst_sys_no (rst_sys_n),
       .rst_cpu_no (rst_cpu_n),
     ); */
  sysctrl #(
      .SocTarget(SocTarget)
  ) u_sysctrl (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o  (apb_rsp[6]),   // Templated
      .rst_sys_no  (rst_sys_n),   // Templated
      .rst_cpu_no  (rst_cpu_n),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_por_ni  (rst_por_ni),
      .apb_req_i  (apb_req[6]),   // Templated
      .wdt_rst_i  (wdt_rst),   // Templated
      .ndmreset_i  (ndmreset),   // Templated
      .pll_locked_i  (pll_locked_i),
      .boot_sel_i  (boot_sel_i)
  );

  /* sha256_cluster AUTO_TEMPLATE (
       .apb_req_i (apb_req[7]),
       .apb_rsp_o (apb_rsp[7]),
       .rst_ni (rst_sys_n),
       .msg_tuser_i (msg_tuser),
       .msg_\(.*\)_[io] (msg_\1),
       .irq_o (irq_sha),
     ); */
  sha256_cluster #(
      .NumCores(NumCores),
      .InFifoDepth(InFifoDepth)
  ) u_cluster (
      /*AUTOINST*/
      // Outputs
      .msg_tready_o  (msg_tready),   // Templated
      .apb_rsp_o  (apb_rsp[7]),   // Templated
      .irq_o   (irq_sha),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_sys_n),   // Templated
      .msg_tvalid_i  (msg_tvalid),   // Templated
      .msg_tdata_i  (msg_tdata),   // Templated
      .msg_tkeep_i  (msg_tkeep),   // Templated
      .msg_tlast_i  (msg_tlast),   // Templated
      .msg_tuser_i  (msg_tuser),   // Templated
      .apb_req_i  (apb_req[7])
  );  // Templated

  assign irq_src = {8'b0, irq_dma, irq_sha, 2'b0, irq_timer_ev, irq_gpio, irq_uart};

  /* intmap AUTO_TEMPLATE (
       .apb_req_i (apb_req[8]),
       .apb_rsp_o (apb_rsp[8]),
       .rst_ni (rst_sys_n),
       .irq_i (irq_src),
       .irq_fast_o (irq_fast),
       .irq_software_o (irq_software),
     ); */
  intmap u_intmap (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp[8]),  // Templated
      .irq_fast_o(irq_fast),  // Templated
      .irq_software_o(irq_software),  // Templated
      // Inputs
      .clk_i(clk_i),
      .rst_ni(rst_sys_n),  // Templated
      .apb_req_i(apb_req[8]),  // Templated
      .irq_i(irq_src)
  );  // Templated

endmodule
