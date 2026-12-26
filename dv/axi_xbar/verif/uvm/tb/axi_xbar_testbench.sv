// File: axi_xbar_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của axi_xbar: mảng interface cho mọi master và slave.
module axi_xbar_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import axi_xbar_dv_pkg::*;
  parameter int unsigned NumMasters = 4;
  parameter int unsigned NumSlaves = 6;
  parameter int unsigned IdWidth = 4;
  parameter int unsigned BurstEn = 1;
  parameter int unsigned MaxOutstanding = 4;
  localparam int unsigned SlvIdWidth = IdWidth + $clog2(NumMasters);

  logic clk = 0;
  always #10 clk = ~clk;
  axi_xbar_ctrl_if ctrl_intf (clk);
  logic [NumMasters-1:0] s_awvalid;
  logic [NumMasters-1:0][31:0] s_awaddr;
  logic [NumMasters-1:0][7:0] s_awlen;
  logic [NumMasters-1:0][2:0] s_awprot;
  logic [NumMasters-1:0] s_wvalid;
  logic [NumMasters-1:0][31:0] s_wdata;
  logic [NumMasters-1:0][3:0] s_wstrb;
  logic [NumMasters-1:0] s_wlast;
  logic [NumMasters-1:0] s_bready;
  logic [NumMasters-1:0] s_arvalid;
  logic [NumMasters-1:0][31:0] s_araddr;
  logic [NumMasters-1:0][7:0] s_arlen;
  logic [NumMasters-1:0][2:0] s_arprot;
  logic [NumMasters-1:0] s_rready;
  logic [NumMasters-1:0][2:0] s_awsize;
  logic [NumMasters-1:0][1:0] s_awburst;
  logic [NumMasters-1:0] s_awlock;
  logic [NumMasters-1:0][3:0] s_awcache;
  logic [NumMasters-1:0][2:0] s_arsize;
  logic [NumMasters-1:0][1:0] s_arburst;
  logic [NumMasters-1:0] s_arlock;
  logic [NumMasters-1:0][3:0] s_arcache;
  logic [NumMasters-1:0][IdWidth-1:0] s_awid;
  logic [NumMasters-1:0][IdWidth-1:0] s_arid;
  logic [NumMasters-1:0] s_awready;
  logic [NumMasters-1:0] s_wready;
  logic [NumMasters-1:0] s_bvalid;
  logic [NumMasters-1:0][1:0] s_bresp;
  logic [NumMasters-1:0] s_arready;
  logic [NumMasters-1:0] s_rvalid;
  logic [NumMasters-1:0][31:0] s_rdata;
  logic [NumMasters-1:0][1:0] s_rresp;
  logic [NumMasters-1:0] s_rlast;
  logic [NumMasters-1:0][IdWidth-1:0] s_bid;
  logic [NumMasters-1:0][IdWidth-1:0] s_rid;
  logic [NumSlaves-1:0] m_awvalid;
  logic [NumSlaves-1:0][31:0] m_awaddr;
  logic [NumSlaves-1:0][7:0] m_awlen;
  logic [NumSlaves-1:0][2:0] m_awprot;
  logic [NumSlaves-1:0] m_wvalid;
  logic [NumSlaves-1:0][31:0] m_wdata;
  logic [NumSlaves-1:0][3:0] m_wstrb;
  logic [NumSlaves-1:0] m_wlast;
  logic [NumSlaves-1:0] m_bready;
  logic [NumSlaves-1:0] m_arvalid;
  logic [NumSlaves-1:0][31:0] m_araddr;
  logic [NumSlaves-1:0][7:0] m_arlen;
  logic [NumSlaves-1:0][2:0] m_arprot;
  logic [NumSlaves-1:0] m_rready;
  logic [NumSlaves-1:0][2:0] m_awsize;
  logic [NumSlaves-1:0][1:0] m_awburst;
  logic [NumSlaves-1:0] m_awlock;
  logic [NumSlaves-1:0][3:0] m_awcache;
  logic [NumSlaves-1:0][2:0] m_arsize;
  logic [NumSlaves-1:0][1:0] m_arburst;
  logic [NumSlaves-1:0] m_arlock;
  logic [NumSlaves-1:0][3:0] m_arcache;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_awid;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_arid;
  logic [NumSlaves-1:0] m_awready;
  logic [NumSlaves-1:0] m_wready;
  logic [NumSlaves-1:0] m_bvalid;
  logic [NumSlaves-1:0][1:0] m_bresp;
  logic [NumSlaves-1:0] m_arready;
  logic [NumSlaves-1:0] m_rvalid;
  logic [NumSlaves-1:0][31:0] m_rdata;
  logic [NumSlaves-1:0][1:0] m_rresp;
  logic [NumSlaves-1:0] m_rlast;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_bid;
  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_rid;

  for (genvar g = 0; g < NumMasters; g++) begin : g_s
    axi_if s_if (
        .clk  (clk),
        .rst_n(ctrl_intf.rst_n)
    );
    assign s_awvalid[g] = s_if.awvalid;
    assign s_awaddr[g] = s_if.awaddr;
    assign s_awlen[g] = s_if.awlen;
    assign s_awprot[g] = s_if.awprot;
    assign s_wvalid[g] = s_if.wvalid;
    assign s_wdata[g] = s_if.wdata;
    assign s_wstrb[g] = s_if.wstrb;
    assign s_wlast[g] = s_if.wlast;
    assign s_bready[g] = s_if.bready;
    assign s_arvalid[g] = s_if.arvalid;
    assign s_araddr[g] = s_if.araddr;
    assign s_arlen[g] = s_if.arlen;
    assign s_arprot[g] = s_if.arprot;
    assign s_rready[g] = s_if.rready;
    assign s_awsize[g] = s_if.awsize;
    assign s_awburst[g] = s_if.awburst;
    assign s_awlock[g] = s_if.awlock;
    assign s_awcache[g] = s_if.awcache;
    assign s_arsize[g] = s_if.arsize;
    assign s_arburst[g] = s_if.arburst;
    assign s_arlock[g] = s_if.arlock;
    assign s_arcache[g] = s_if.arcache;
    assign s_awid[g] = s_if.awid[IdWidth-1:0];
    assign s_arid[g] = s_if.arid[IdWidth-1:0];
    assign s_if.awready = s_awready[g];
    assign s_if.wready = s_wready[g];
    assign s_if.bvalid = s_bvalid[g];
    assign s_if.bresp = s_bresp[g];
    assign s_if.arready = s_arready[g];
    assign s_if.rvalid = s_rvalid[g];
    assign s_if.rdata = s_rdata[g];
    assign s_if.rresp = s_rresp[g];
    assign s_if.rlast = s_rlast[g];
    assign s_if.bid = 12'(s_bid[g]);
    assign s_if.rid = 12'(s_rid[g]);
    initial uvm_config_db#(virtual axi_if)::set(null, "*", $sformatf("s%0d", g), s_if);
  end

  for (genvar g = 0; g < NumSlaves; g++) begin : g_m
    axi_if m_if (
        .clk  (clk),
        .rst_n(ctrl_intf.rst_n)
    );
    assign m_if.awvalid = m_awvalid[g];
    assign m_if.awaddr = m_awaddr[g];
    assign m_if.awlen = m_awlen[g];
    assign m_if.awprot = m_awprot[g];
    assign m_if.wvalid = m_wvalid[g];
    assign m_if.wdata = m_wdata[g];
    assign m_if.wstrb = m_wstrb[g];
    assign m_if.wlast = m_wlast[g];
    assign m_if.bready = m_bready[g];
    assign m_if.arvalid = m_arvalid[g];
    assign m_if.araddr = m_araddr[g];
    assign m_if.arlen = m_arlen[g];
    assign m_if.arprot = m_arprot[g];
    assign m_if.rready = m_rready[g];
    assign m_if.awsize = m_awsize[g];
    assign m_if.awburst = m_awburst[g];
    assign m_if.awlock = m_awlock[g];
    assign m_if.awcache = m_awcache[g];
    assign m_if.arsize = m_arsize[g];
    assign m_if.arburst = m_arburst[g];
    assign m_if.arlock = m_arlock[g];
    assign m_if.arcache = m_arcache[g];
    assign m_if.awid = 12'(m_awid[g]);
    assign m_if.arid = 12'(m_arid[g]);
    assign m_awready[g] = m_if.awready;
    assign m_wready[g] = m_if.wready;
    assign m_bvalid[g] = m_if.bvalid;
    assign m_bresp[g] = m_if.bresp;
    assign m_arready[g] = m_if.arready;
    assign m_rvalid[g] = m_if.rvalid;
    assign m_rdata[g] = m_if.rdata;
    assign m_rresp[g] = m_if.rresp;
    assign m_rlast[g] = m_if.rlast;
    assign m_bid[g] = m_if.bid[SlvIdWidth-1:0];
    assign m_rid[g] = m_if.rid[SlvIdWidth-1:0];
    initial uvm_config_db#(virtual axi_if)::set(null, "*", $sformatf("m%0d", g), m_if);
  end

  axi_xbar #(
      .NumMasters    (NumMasters),
      .NumSlaves     (NumSlaves),
      .IdWidth       (IdWidth),
      .BurstEn       (BurstEn != 0),
      .MaxOutstanding(MaxOutstanding)
  ) u_dut (
      .clk_i(clk),
      .rst_ni(ctrl_intf.rst_n),
      .s_awvalid_i(s_awvalid),
      .s_awaddr_i(s_awaddr),
      .s_awlen_i(s_awlen),
      .s_awprot_i(s_awprot),
      .s_wvalid_i(s_wvalid),
      .s_wdata_i(s_wdata),
      .s_wstrb_i(s_wstrb),
      .s_wlast_i(s_wlast),
      .s_bready_i(s_bready),
      .s_arvalid_i(s_arvalid),
      .s_araddr_i(s_araddr),
      .s_arlen_i(s_arlen),
      .s_arprot_i(s_arprot),
      .s_rready_i(s_rready),
      .s_awsize_i(s_awsize),
      .s_awburst_i(s_awburst),
      .s_awlock_i(s_awlock),
      .s_awcache_i(s_awcache),
      .s_arsize_i(s_arsize),
      .s_arburst_i(s_arburst),
      .s_arlock_i(s_arlock),
      .s_arcache_i(s_arcache),
      .s_awid_i(s_awid),
      .s_arid_i(s_arid),
      .s_awready_o(s_awready),
      .s_wready_o(s_wready),
      .s_bvalid_o(s_bvalid),
      .s_bresp_o(s_bresp),
      .s_arready_o(s_arready),
      .s_rvalid_o(s_rvalid),
      .s_rdata_o(s_rdata),
      .s_rresp_o(s_rresp),
      .s_rlast_o(s_rlast),
      .s_bid_o(s_bid),
      .s_rid_o(s_rid),
      .m_awvalid_o(m_awvalid),
      .m_awaddr_o(m_awaddr),
      .m_awlen_o(m_awlen),
      .m_awprot_o(m_awprot),
      .m_wvalid_o(m_wvalid),
      .m_wdata_o(m_wdata),
      .m_wstrb_o(m_wstrb),
      .m_wlast_o(m_wlast),
      .m_bready_o(m_bready),
      .m_arvalid_o(m_arvalid),
      .m_araddr_o(m_araddr),
      .m_arlen_o(m_arlen),
      .m_arprot_o(m_arprot),
      .m_rready_o(m_rready),
      .m_awsize_o(m_awsize),
      .m_awburst_o(m_awburst),
      .m_awlock_o(m_awlock),
      .m_awcache_o(m_awcache),
      .m_arsize_o(m_arsize),
      .m_arburst_o(m_arburst),
      .m_arlock_o(m_arlock),
      .m_arcache_o(m_arcache),
      .m_awid_o(m_awid),
      .m_arid_o(m_arid),
      .m_awready_i(m_awready),
      .m_wready_i(m_wready),
      .m_bvalid_i(m_bvalid),
      .m_bresp_i(m_bresp),
      .m_arready_i(m_arready),
      .m_rvalid_i(m_rvalid),
      .m_rdata_i(m_rdata),
      .m_rresp_i(m_rresp),
      .m_rlast_i(m_rlast),
      .m_bid_i(m_bid),
      .m_rid_i(m_rid)
  );

  initial begin
    axi_xbar_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.M        = NumMasters;
    cfg.S        = NumSlaves;
    cfg.IdWidth  = IdWidth;
    cfg.MaxOut   = MaxOutstanding;
    cfg.BurstEn  = BurstEn != 0;
    uvm_config_db#(axi_xbar_config)::set(null, "*", "cfg", cfg);
    #0 run_test();  // sau khi mọi khối generate đã đặt interface
  end
endmodule
