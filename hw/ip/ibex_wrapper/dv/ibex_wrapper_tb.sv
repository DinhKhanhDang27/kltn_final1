// Wrapper testbench của ibex_wrapper: cổng AXI theo tiền tố m0_axi_* (lệnh, chỉ đọc) và m1_axi_* (dữ liệu) cho cocotbext-axi,
// các trường AXI cố định thêm vào, ngắt và boot_addr điều khiển từ cocotb. Chỉ dùng cho DV (extra_rtl trong tests.yml).
`timescale 1ns / 1ps
module ibex_wrapper_tb #(
    parameter int unsigned IdWidth = 4
) (
    input logic clk_i,
    input logic rst_ni,

    input  logic [31:0] boot_addr,
    input  logic        irq_software,
    input  logic        irq_timer,
    input  logic [14:0] irq_fast,
    output logic        core_sleep,

    output logic               m0_axi_arvalid,
    input  logic               m0_axi_arready,
    output logic [IdWidth-1:0] m0_axi_arid,
    output logic [       31:0] m0_axi_araddr,
    output logic [        7:0] m0_axi_arlen,
    output logic [        2:0] m0_axi_arsize,
    output logic [        1:0] m0_axi_arburst,
    output logic               m0_axi_arlock,
    output logic [        3:0] m0_axi_arcache,
    output logic [        2:0] m0_axi_arprot,
    input  logic               m0_axi_rvalid,
    output logic               m0_axi_rready,
    input  logic [IdWidth-1:0] m0_axi_rid,
    input  logic [       31:0] m0_axi_rdata,
    input  logic [        1:0] m0_axi_rresp,
    input  logic               m0_axi_rlast,

    output logic               m1_axi_awvalid,
    input  logic               m1_axi_awready,
    output logic [IdWidth-1:0] m1_axi_awid,
    output logic [       31:0] m1_axi_awaddr,
    output logic [        7:0] m1_axi_awlen,
    output logic [        2:0] m1_axi_awsize,
    output logic [        1:0] m1_axi_awburst,
    output logic               m1_axi_awlock,
    output logic [        3:0] m1_axi_awcache,
    output logic [        2:0] m1_axi_awprot,
    output logic               m1_axi_wvalid,
    input  logic               m1_axi_wready,
    output logic [       31:0] m1_axi_wdata,
    output logic [        3:0] m1_axi_wstrb,
    output logic               m1_axi_wlast,
    input  logic               m1_axi_bvalid,
    output logic               m1_axi_bready,
    input  logic [IdWidth-1:0] m1_axi_bid,
    input  logic [        1:0] m1_axi_bresp,
    output logic               m1_axi_arvalid,
    input  logic               m1_axi_arready,
    output logic [IdWidth-1:0] m1_axi_arid,
    output logic [       31:0] m1_axi_araddr,
    output logic [        7:0] m1_axi_arlen,
    output logic [        2:0] m1_axi_arsize,
    output logic [        1:0] m1_axi_arburst,
    output logic               m1_axi_arlock,
    output logic [        3:0] m1_axi_arcache,
    output logic [        2:0] m1_axi_arprot,
    input  logic               m1_axi_rvalid,
    output logic               m1_axi_rready,
    input  logic [IdWidth-1:0] m1_axi_rid,
    input  logic [       31:0] m1_axi_rdata,
    input  logic [        1:0] m1_axi_rresp,
    input  logic               m1_axi_rlast
);

  assign m0_axi_arlock  = 1'b0;
  assign m0_axi_arcache = 4'd0;
  assign m1_axi_awlock  = 1'b0;
  assign m1_axi_awcache = 4'd0;
  assign m1_axi_arlock  = 1'b0;
  assign m1_axi_arcache = 4'd0;

  logic double_fault;

  ibex_wrapper #(
      .IdWidth(IdWidth)
  ) u_dut (
      .clk_i,
      .rst_ni,
      .boot_addr_i        (boot_addr),
      .irq_software_i     (irq_software),
      .irq_timer_i        (irq_timer),
      .irq_fast_i         (irq_fast),
      .debug_req_i        (1'b0),
      .core_sleep_o       (core_sleep),
      .double_fault_seen_o(double_fault),
      .m0_awvalid_o       (),
      .m0_awready_i       (1'b0),
      .m0_awid_o          (),
      .m0_awaddr_o        (),
      .m0_awlen_o         (),
      .m0_awsize_o        (),
      .m0_awburst_o       (),
      .m0_awprot_o        (),
      .m0_wvalid_o        (),
      .m0_wready_i        (1'b0),
      .m0_wdata_o         (),
      .m0_wstrb_o         (),
      .m0_wlast_o         (),
      .m0_bvalid_i        (1'b0),
      .m0_bready_o        (),
      .m0_bresp_i         (2'b00),
      .m0_arvalid_o       (m0_axi_arvalid),
      .m0_arready_i       (m0_axi_arready),
      .m0_arid_o          (m0_axi_arid),
      .m0_araddr_o        (m0_axi_araddr),
      .m0_arlen_o         (m0_axi_arlen),
      .m0_arsize_o        (m0_axi_arsize),
      .m0_arburst_o       (m0_axi_arburst),
      .m0_arprot_o        (m0_axi_arprot),
      .m0_rvalid_i        (m0_axi_rvalid),
      .m0_rready_o        (m0_axi_rready),
      .m0_rdata_i         (m0_axi_rdata),
      .m0_rresp_i         (m0_axi_rresp),
      .m1_awvalid_o       (m1_axi_awvalid),
      .m1_awready_i       (m1_axi_awready),
      .m1_awid_o          (m1_axi_awid),
      .m1_awaddr_o        (m1_axi_awaddr),
      .m1_awlen_o         (m1_axi_awlen),
      .m1_awsize_o        (m1_axi_awsize),
      .m1_awburst_o       (m1_axi_awburst),
      .m1_awprot_o        (m1_axi_awprot),
      .m1_wvalid_o        (m1_axi_wvalid),
      .m1_wready_i        (m1_axi_wready),
      .m1_wdata_o         (m1_axi_wdata),
      .m1_wstrb_o         (m1_axi_wstrb),
      .m1_wlast_o         (m1_axi_wlast),
      .m1_bvalid_i        (m1_axi_bvalid),
      .m1_bready_o        (m1_axi_bready),
      .m1_bresp_i         (m1_axi_bresp),
      .m1_arvalid_o       (m1_axi_arvalid),
      .m1_arready_i       (m1_axi_arready),
      .m1_arid_o          (m1_axi_arid),
      .m1_araddr_o        (m1_axi_araddr),
      .m1_arlen_o         (m1_axi_arlen),
      .m1_arsize_o        (m1_axi_arsize),
      .m1_arburst_o       (m1_axi_arburst),
      .m1_arprot_o        (m1_axi_arprot),
      .m1_rvalid_i        (m1_axi_rvalid),
      .m1_rready_o        (m1_axi_rready),
      .m1_rdata_i         (m1_axi_rdata),
      .m1_rresp_i         (m1_axi_rresp)
  );

  logic unused;
  assign unused = ^{double_fault, m0_axi_rid, m0_axi_rlast, m1_axi_bid, m1_axi_rid, m1_axi_rlast};

endmodule
