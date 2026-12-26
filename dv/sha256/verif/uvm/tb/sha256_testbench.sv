// File: sha256_testbench.sv
// Tác giả: Phạm Chí Đạt
// Top testbench của sha256: engine (đường AXIS) và core (đường block) cùng có mặt.
module sha256_testbench;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import sha256_dv_pkg::*;
  import sha256_pkg::init_e;
  parameter int unsigned DoubleBuf = 1;

  logic clk = 0;
  always #10 clk = ~clk;
  sha256_ctrl_if ctrl_intf (clk);
  axis_if axis (
      .clk  (clk),
      .rst_n(ctrl_intf.rst_n)
  );

  sha256_engine #(
      .DoubleBuf(DoubleBuf != 0)
  ) u_dut (
      .clk_i        (clk),
      .rst_ni       (ctrl_intf.rst_n),
      .msg_tvalid_i (axis.tvalid),
      .msg_tready_o (axis.tready),
      .msg_tdata_i  (axis.tdata),
      .msg_tkeep_i  (axis.tkeep),
      .msg_tlast_i  (axis.tlast),
      .msg_init_i   (init_e'(axis.tuser[1:0])),
      .msg_nopad_i  (axis.tuser[2]),
      .msg_len_off_i(axis.tuser[10:3]),
      .msg_state_i  (axis.tuser[266:11]),
      .res_valid_o  (ctrl_intf.res_valid),
      .res_ready_i  (ctrl_intf.res_ready),
      .res_digest_o (ctrl_intf.res_digest),
      .busy_o       (ctrl_intf.busy),
      .proto_err_o  (ctrl_intf.proto_err)
  );

  sha256_core u_core (
      .clk_i         (clk),
      .rst_ni        (ctrl_intf.rst_n),
      .blk_valid_i   (ctrl_intf.blk_valid),
      .blk_ready_o   (ctrl_intf.blk_ready),
      .blk_data_i    (ctrl_intf.blk_data),
      .blk_init_i    (init_e'(ctrl_intf.blk_init)),
      .blk_state_i   (ctrl_intf.blk_state),
      .ld_en_i       (1'b0),
      .ld_word_i     (32'd0),
      .digest_valid_o(ctrl_intf.dg_valid),
      .digest_o      (ctrl_intf.dg),
      .busy_o        ()
  );

  initial begin
    sha256_config cfg = new("cfg");
    cfg.ctrl_vif  = ctrl_intf;
    cfg.axis_vif  = axis;
    cfg.DoubleBuf = DoubleBuf != 0;
    uvm_config_db#(sha256_config)::set(null, "*", "cfg", cfg);
    run_test();
  end
endmodule
