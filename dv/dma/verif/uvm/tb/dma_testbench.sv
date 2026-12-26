// File: dma_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của dma; NumCores khác 0 thì nối thêm sha256_cluster vào đường AXIS.
module dma_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dma_dv_pkg::*;
  parameter int unsigned DmaMaxBurst = 16;
  parameter int unsigned IdWidth = 4;
  parameter int unsigned NumCores = 0;

  logic clk = 0;
  always #10 clk = ~clk;
  dma_ctrl_if ctrl_intf (clk);
  axi_if axi_s (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  axi_if axi_m (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  axis_if axis (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  apb_if apb_intf (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  logic [IdWidth-1:0] s_bid, s_rid;
  assign axi_s.bid = 12'(s_bid);
  assign axi_s.rid = 12'(s_rid);
  assign axi_m.arid = 12'd0;
  assign axi_m.arprot = 3'd0;

  logic tvalid, tlast, cl_tready;
  logic [31:0] tdata;
  logic [ 3:0] tkeep;
  logic [52:0] tuser;
  assign axis.tvalid = NumCores != 0 ? 1'b0 : tvalid;
  assign axis.tdata  = tdata;
  assign axis.tkeep  = tkeep;
  assign axis.tlast  = tlast;
  assign axis.tuser  = 300'(tuser);

  apb_pkg::apb_req_t apb_req;
  apb_pkg::apb_rsp_t apb_rsp;
  always_comb begin
    apb_req         = '0;
    apb_req.psel    = apb_intf.psel;
    apb_req.penable = apb_intf.penable;
    apb_req.pwrite  = apb_intf.pwrite;
    apb_req.paddr   = apb_intf.paddr;
    apb_req.pwdata  = apb_intf.pwdata;
    apb_req.pstrb   = apb_intf.pstrb;
  end
  assign apb_intf.pready  = apb_rsp.pready;
  assign apb_intf.prdata  = apb_rsp.prdata;
  assign apb_intf.pslverr = apb_rsp.pslverr;
  if (NumCores != 0) begin : g_cluster
    sha256_cluster #(
        .NumCores(NumCores)
    ) u_cluster (
        .clk_i       (clk),
        .rst_ni      (ctrl_intf.rst_n),
        .msg_tvalid_i(tvalid),
        .msg_tready_o(cl_tready),
        .msg_tdata_i (tdata),
        .msg_tkeep_i (tkeep),
        .msg_tlast_i (tlast),
        .msg_tuser_i (sha256_cluster_pkg::msg_user_t'(tuser)),
        .apb_req_i   (apb_req),
        .apb_rsp_o   (apb_rsp),
        .irq_o       ()
    );
    // xsim 2023.2 bỏ mất phép gán của lane_d khi biến rộng 1 bit (docs/uvm_bug_report.md): cấp lại đúng phương trình RTL
    if (NumCores == 2) begin : g_xsim_lane
      initial
        force u_cluster.u_ingress.lane_d = u_cluster.u_ingress.soft_rst_i ? 1'b0 :
             u_cluster.u_ingress.lane_adv ? u_cluster.u_ingress.lane_inc : u_cluster.u_ingress.lane_q;
    end
  end else begin : g_no_cluster
    assign cl_tready = 1'b0;
    assign apb_rsp   = '{pready: 1'b1, default: '0};
  end

  dma #(
      .DmaMaxBurst(DmaMaxBurst),
      .IdWidth    (IdWidth)
  ) u_dut (
      .clk_i       (clk),
      .rst_ni      (ctrl_intf.rst_n),
      .s_awvalid_i (axi_s.awvalid),
      .s_awaddr_i  (axi_s.awaddr),
      .s_awlen_i   (axi_s.awlen),
      .s_awprot_i  (axi_s.awprot),
      .s_wvalid_i  (axi_s.wvalid),
      .s_wdata_i   (axi_s.wdata),
      .s_wstrb_i   (axi_s.wstrb),
      .s_wlast_i   (axi_s.wlast),
      .s_bready_i  (axi_s.bready),
      .s_arvalid_i (axi_s.arvalid),
      .s_araddr_i  (axi_s.araddr),
      .s_arlen_i   (axi_s.arlen),
      .s_arprot_i  (axi_s.arprot),
      .s_rready_i  (axi_s.rready),
      .s_awid_i    (axi_s.awid[IdWidth-1:0]),
      .s_arid_i    (axi_s.arid[IdWidth-1:0]),
      .s_awready_o (axi_s.awready),
      .s_wready_o  (axi_s.wready),
      .s_bvalid_o  (axi_s.bvalid),
      .s_bresp_o   (axi_s.bresp),
      .s_arready_o (axi_s.arready),
      .s_rvalid_o  (axi_s.rvalid),
      .s_rdata_o   (axi_s.rdata),
      .s_rresp_o   (axi_s.rresp),
      .s_rlast_o   (axi_s.rlast),
      .s_bid_o     (s_bid),
      .s_rid_o     (s_rid),
      .m_arvalid_o (axi_m.arvalid),
      .m_arready_i (axi_m.arready),
      .m_araddr_o  (axi_m.araddr),
      .m_arlen_o   (axi_m.arlen),
      .m_rvalid_i  (axi_m.rvalid),
      .m_rready_o  (axi_m.rready),
      .m_rdata_i   (axi_m.rdata),
      .m_rresp_i   (axi_m.rresp),
      .m_rlast_i   (axi_m.rlast),
      .msg_tvalid_o(tvalid),
      .msg_tready_i(NumCores != 0 ? cl_tready : axis.tready),
      .msg_tdata_o (tdata),
      .msg_tkeep_o (tkeep),
      .msg_tlast_o (tlast),
      .msg_tuser_o (tuser),
      .irq_o       (ctrl_intf.irq)
  );

  initial begin
    dma_config cfg = new("cfg");
    cfg.ctrl_vif = ctrl_intf;
    cfg.axi_vif  = axi_s;
    cfg.mem_vif  = axi_m;
    cfg.axis_vif = axis;
    cfg.apb_vif  = apb_intf;
    cfg.MaxBurst = DmaMaxBurst;
    cfg.IdWidth  = IdWidth;
    cfg.NumCores = NumCores;
    uvm_config_db#(dma_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
