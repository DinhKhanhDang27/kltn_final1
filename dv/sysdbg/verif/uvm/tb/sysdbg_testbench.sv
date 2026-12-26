// File: sysdbg_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench: Mode 0 là DTM với DM giả, 1 là sysdbg có Debug Module thật, 2 là DTM sau bộ bọc sld_virtual_jtag.
module sysdbg_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import sysdbg_dv_pkg::*;
  parameter int unsigned AbitsWidth = 7;
  parameter int unsigned Mode = 0;

  logic clk = 0;
  always #10 clk = ~clk;
  sysdbg_ctrl_if c (clk);

  if (Mode == 0) begin : g_dtm
    logic [AbitsWidth-1:0] a;
    assign c.req_addr = 7'(a);
    sysdbg_dtm #(
        .AbitsWidth(AbitsWidth)
    ) u_dut (
        .clk_tck_i       (c.tck),
        .rst_tck_ni      (c.rst_n),
        .ir_i            (c.ir),
        .capture_i       (c.capture),
        .shift_i         (c.shift),
        .update_i        (c.update),
        .tdi_i           (c.tdi),
        .tdo_o           (c.tdo),
        .clk_i           (clk),
        .rst_ni          (c.rst_n),
        .dmi_req_valid_o (c.req_valid),
        .dmi_req_ready_i (c.req_ready),
        .dmi_req_addr_o  (a),
        .dmi_req_data_o  (c.req_data),
        .dmi_req_op_o    (c.req_op),
        .dmi_resp_valid_i(c.resp_valid),
        .dmi_resp_ready_o(c.resp_ready),
        .dmi_resp_data_i (c.resp_data),
        .dmi_resp_resp_i (c.resp_resp),
        .dmi_rst_no      (c.dmi_rst_n)
    );
  end else if (Mode == 1) begin : g_dm
    sysdbg u_dut (
        .clk_i         (clk),
        .rst_por_ni    (c.rst_n),
        .clk_tck_i     (c.tck),
        .rst_tck_ni    (c.rst_n),
        .ir_i          (c.ir),
        .capture_i     (c.capture),
        .shift_i       (c.shift),
        .update_i      (c.update),
        .tdi_i         (c.tdi),
        .tdo_o         (c.tdo),
        .debug_req_o   (c.debug_req),
        .ndmreset_o    (c.ndmreset),
        .ndmreset_ack_i(c.ndmreset_ack),
        .dmactive_o    (c.dmactive),
        .slv_req_i     (c.slv_req),
        .slv_we_i      (c.slv_we),
        .slv_addr_i    (c.slv_addr),
        .slv_be_i      (c.slv_be),
        .slv_wdata_i   (c.slv_wdata),
        .slv_gnt_o     (c.slv_gnt),
        .slv_rvalid_o  (c.slv_rvalid),
        .slv_rdata_o   (c.slv_rdata),
        .sba_req_o     (c.sba_req),
        .sba_we_o      (c.sba_we),
        .sba_addr_o    (c.sba_addr),
        .sba_be_o      (c.sba_be),
        .sba_wdata_o   (c.sba_wdata),
        .sba_gnt_i     (c.sba_gnt),
        .sba_rvalid_i  (c.sba_rvalid),
        .sba_rdata_i   (c.sba_rdata),
        .sba_err_i     (c.sba_err)
    );
    // Hai khối always_comb của dm_mem (mã vendor) kích nhau: gán mặc định rồi gán lại làm xsim lặp mãi trong một thời điểm.
    // Cấp hai tín hiệu nối ngược bằng đúng phương trình của chúng để cắt vòng (docs/uvm_bug_report.md).
    initial begin
      force u_dut.u_dm.i_dm_mem.go = (u_dut.u_dm.i_dm_mem.state_q == 2'd1) && !u_dut.u_dm.i_dm_mem.ndmreset_i;
      force u_dut.u_dm.i_dm_mem.cmdbusy_o = (u_dut.u_dm.i_dm_mem.state_q != 2'd0);
    end
    // Yêu cầu DMI giữa DTM và dm_top, để scoreboard kiểm như ở Mode 0
    assign c.req_valid = u_dut.dmi_req_valid_o;
    assign c.req_ready = u_dut.dmi_req_ready_i;
    assign c.req_addr  = u_dut.dmi_req_addr_o;
    assign c.req_data  = u_dut.dmi_req_data_o;
    assign c.req_op    = u_dut.dmi_req_op_o;
    assign c.resp_ready = 0;
    assign c.dmi_rst_n = 1;
  end else begin : g_vjtag
    tb_sysdbg_vjtag u_dut (
        .clk_i           (clk),
        .rst_ni          (c.rst_n),
        .tdo_o           (c.tdo),
        .dmi_req_valid_o (c.req_valid),
        .dmi_req_ready_i (c.req_ready),
        .dmi_req_addr_o  (c.req_addr),
        .dmi_req_data_o  (c.req_data),
        .dmi_req_op_o    (c.req_op),
        .dmi_resp_valid_i(c.resp_valid),
        .dmi_resp_ready_o(c.resp_ready),
        .dmi_resp_data_i (c.resp_data),
        .dmi_resp_resp_i (c.resp_resp),
        .dmi_rst_no      (c.dmi_rst_n)
    );
    always @(c.tck) u_dut.u_wrap.u_vjtag.sim_tck = c.tck;
    always @(c.tdi) u_dut.u_wrap.u_vjtag.sim_tdi = c.tdi;
    always @(c.ir) u_dut.u_wrap.u_vjtag.sim_ir_in = c.ir;
    always @(c.capture) u_dut.u_wrap.u_vjtag.sim_cdr = c.capture;
    always @(c.shift) u_dut.u_wrap.u_vjtag.sim_sdr = c.shift;
    always @(c.update) u_dut.u_wrap.u_vjtag.sim_udr = c.update;
  end

  initial begin
    sysdbg_config cfg = new("cfg");
    cfg.ctrl_vif = c;
    cfg.Abits    = AbitsWidth;
    cfg.Mode     = Mode;
    uvm_config_db#(sysdbg_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
