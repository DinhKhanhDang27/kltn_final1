// File: sha256_cluster_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của sha256_cluster.
module sha256_cluster_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import sha256_cluster_dv_pkg::*;
  parameter int unsigned NumCores = 4;
  parameter int unsigned InFifoDepth = 1024;
  parameter int unsigned ResFifoDepth = 16;
  parameter int unsigned CpuFifoDepth = 16;

  logic clk = 0;
  always #10 clk = ~clk;
  sha256_cluster_ctrl_if ctrl_intf (clk);
  apb_if apb_intf (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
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
    apb_req.pprot   = apb_intf.pprot;
  end
  assign apb_intf.pready  = apb_rsp.pready;
  assign apb_intf.prdata  = apb_rsp.prdata;
  assign apb_intf.pslverr = apb_rsp.pslverr;
  axis_if axis (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );
  // tuser của agent: {frame_id, stream_id, mode, hmac, keyslot}

  sha256_cluster #(
      .NumCores    (NumCores),
      .InFifoDepth (InFifoDepth),
      .ResFifoDepth(ResFifoDepth),
      .CpuFifoDepth(CpuFifoDepth)
  ) u_dut (
      .clk_i       (clk),
      .rst_ni      (ctrl_intf.rst_n),
      .msg_tvalid_i(axis.tvalid),
      .msg_tready_o(axis.tready),
      .msg_tdata_i (axis.tdata),
      .msg_tkeep_i (axis.tkeep),
      .msg_tlast_i (axis.tlast),
      .msg_tuser_i (sha256_cluster_pkg::msg_user_t'(axis.tuser[52:0])),
      .apb_req_i   (apb_req),
      .apb_rsp_o   (apb_rsp),
      .irq_o       (ctrl_intf.irq)
  );
  // xsim 2023.2 bỏ mất phép gán của lane_d khi biến rộng 1 bit (docs/uvm_bug_report.md): cấp lại đúng phương trình RTL
  if (NumCores <= 2) begin : g_xsim_lane
    initial
      force u_dut.u_ingress.lane_d = u_dut.u_ingress.soft_rst_i ? 1'b0 :
              u_dut.u_ingress.lane_adv ? u_dut.u_ingress.lane_inc : u_dut.u_ingress.lane_q;
  end

  initial begin
    sha256_cluster_config cfg = new("cfg");
    cfg.ctrl_vif     = ctrl_intf;
    cfg.apb_vif      = apb_intf;
    cfg.axis_vif     = axis;
    cfg.NumCores     = NumCores;
    cfg.InFifoDepth  = InFifoDepth;
    cfg.ResFifoDepth = ResFifoDepth;
    cfg.CpuFifoDepth = CpuFifoDepth;
    uvm_config_db#(sha256_cluster_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
