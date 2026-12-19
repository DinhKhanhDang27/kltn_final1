// =============================================================================
// sysdbg_dtm.sv — Debug Transport Module (DTM) di động: IDCODE, DTMCS, DMI qua giao diện quét
//
// Tham chiếu: sysdbg_spec.md (BLK-SYSDBG-001); RISC-V External Debug Support 0.13.2 mục 6.1
// (docs/references/specs/riscv-debug-spec-0.13.2.pdf); D53, D54.
//
// Thay `dmi_jtag` + `dmi_jtag_tap` của upstream (D53). Không có TAP: bộ quét bên ngoài (sld_virtual_jtag của
// Quartus, hoặc mô hình cocotb) đã giải mã trạng thái TAP và đưa vào:
//   ir_i      lệnh hiện hành (0x01 IDCODE, 0x10 DTMCS, 0x11 DMI, còn lại BYPASS)
//   capture_i xung 1 chu kỳ clk_tck_i tại Capture-DR   shift_i mức cao suốt Shift-DR
//   update_i  xung 1 chu kỳ tại Update-DR              tdi_i/tdo_o dữ liệu quét (LSB ra trước)
//
// Hai miền clock: scan (clk_tck_i, reset rst_tck_ni) và Debug Module (clk_i, reset rst_ni).
// Yêu cầu giao yêu cầu DMI qua CDC bắt tay hai pha (toggle + 2 FF):
//   scan  --req_tog-->  clk_i  : đưa dmi_req_* tới DM (valid giữ tới khi ready)
//   clk_i --rsp_tog-->  scan   : kết quả (data, resp) được chốt ở clk_i, ổn định trước khi toggle sang scan
//   scan  --clr_tog-->  clk_i --ack_tog--> scan : dmihardreset, hủy giao dịch đang bay, phát xung dmi_rst_no
// Giả định: clk_tck_i chậm hơn clk_i (upstream riscv-dbg cũng có giới hạn này); rst_tck_ni và rst_ni
// được đặt cùng lúc khi bật nguồn (cả hai nối rst_por_ni ở top).
//
// Quy ước trạng thái dính (Debug Spec 6.1.5): op = 0 hoàn tất, 2 lỗi, 3 bận; 2 và 3 dính, chỉ xóa bằng
// dmireset (DTMCS bit 16). Lệnh DMI mới bị bỏ qua khi trạng thái dính khác 0 hoặc khi còn giao dịch đang bay.
// =============================================================================
module sysdbg_dtm #(
    parameter int unsigned AbitsWidth = 7,
    parameter logic [31:0] IdcodeValue = 32'h15D1_7DB3,
    parameter int unsigned IdleCycles = 1
) (
    // Miền scan
    input  logic       clk_tck_i,
    input  logic       rst_tck_ni,
    input  logic [4:0] ir_i,
    input  logic       capture_i,
    input  logic       shift_i,
    input  logic       update_i,
    input  logic       tdi_i,
    output logic       tdo_o,

    // Miền Debug Module
    input  logic                  clk_i,
    input  logic                  rst_ni,
    output logic                  dmi_req_valid_o,
    input  logic                  dmi_req_ready_i,
    output logic [AbitsWidth-1:0] dmi_req_addr_o,
    output logic [          31:0] dmi_req_data_o,
    output logic [           1:0] dmi_req_op_o,
    input  logic                  dmi_resp_valid_i,
    output logic                  dmi_resp_ready_o,
    input  logic [          31:0] dmi_resp_data_i,
    input  logic [           1:0] dmi_resp_resp_i,
    output logic                  dmi_rst_no
);

  localparam int unsigned DmiLen = AbitsWidth + 34;

  localparam logic [4:0] IrIdcode = 5'h01;
  localparam logic [4:0] IrDtmcs = 5'h10;
  localparam logic [4:0] IrDmi = 5'h11;

  // Mã op của DMI (Debug Spec 6.1.5), cũng là mã op gửi cho DM (dm_pkg::dtm_op_e)
  localparam logic [1:0] OpNop = 2'd0;
  localparam logic [1:0] OpRead = 2'd1;
  localparam logic [1:0] OpWrite = 2'd2;
  // Trạng thái op khi đọc DMI / dmistat của DTMCS
  localparam logic [1:0] StatOk = 2'd0;
  localparam logic [1:0] StatFailed = 2'd2;
  localparam logic [1:0] StatBusy = 2'd3;

  // ---------------------------------------------------------------------------
  // Miền scan (clk_tck_i)
  // ---------------------------------------------------------------------------
  logic sel_idcode;
  logic sel_dtmcs;
  logic sel_dmi;

  assign sel_idcode = (ir_i == IrIdcode);
  assign sel_dtmcs  = (ir_i == IrDtmcs);
  assign sel_dmi    = (ir_i == IrDmi);

  // Thanh ghi dịch của từng thanh ghi dữ liệu
  logic [31:0] idcode_sr_d, idcode_sr_q;
  logic [31:0] dtmcs_sr_d, dtmcs_sr_q;
  logic [DmiLen-1:0] dmi_sr_d, dmi_sr_q;
  logic byp_d, byp_q;

  // Trạng thái giao dịch DMI
  logic [AbitsWidth-1:0] addr_d, addr_q;
  logic [31:0] data_d, data_q;
  logic [1:0] op_d, op_q;  // op đã phát đi (đọc/ghi)
  logic [1:0] err_d, err_q;  // trạng thái dính
  logic inflight_d, inflight_q;  // có giao dịch đang bay (hoặc đang chờ hủy)
  logic clrwait_d, clrwait_q;  // đang chờ DM xác nhận hủy (dmihardreset)
  logic req_tog_d, req_tog_q;
  logic clr_tog_d, clr_tog_q;
  logic rsp_seen_d, rsp_seen_q;
  logic ack_seen_d, ack_seen_q;

  // Đồng bộ các toggle từ miền clk_i về miền scan
  logic [1:0] rsp_sync_q;
  logic [1:0] ack_sync_q;

  // Dữ liệu kết quả (miền clk_i), chỉ đọc sau khi toggle rsp đã sang miền scan
  logic [31:0] rsp_data_q;
  logic [1:0] rsp_resp_q;
  logic rsp_tog_q;
  logic ack_tog_q;

  logic rsp_pending;
  logic ack_pending;
  logic dtmcs_reset_wr;
  logic dtmcs_hardreset_wr;
  logic busy_evt;
  logic fail_evt;
  logic [1:0] cap_stat;

  assign rsp_pending = (rsp_sync_q[1] != rsp_seen_q);
  assign ack_pending = (ack_sync_q[1] != ack_seen_q);
  assign dtmcs_reset_wr = update_i && sel_dtmcs && dtmcs_sr_q[16];
  assign dtmcs_hardreset_wr = update_i && sel_dtmcs && dtmcs_sr_q[17];

  always_comb begin : p_scan
    idcode_sr_d = idcode_sr_q;
    dtmcs_sr_d  = dtmcs_sr_q;
    dmi_sr_d    = dmi_sr_q;
    byp_d       = byp_q;
    addr_d      = addr_q;
    data_d      = data_q;
    op_d        = op_q;
    err_d       = err_q;
    inflight_d  = inflight_q;
    clrwait_d   = clrwait_q;
    req_tog_d   = req_tog_q;
    clr_tog_d   = clr_tog_q;
    rsp_seen_d  = rsp_seen_q;
    ack_seen_d  = ack_seen_q;
    busy_evt    = 1'b0;
    fail_evt    = 1'b0;
    cap_stat    = err_q;

    // 1. DM đã xác nhận hủy giao dịch: hết chờ (phản hồi mồ côi, nếu có, được bỏ ở bước 2)
    if (clrwait_q && ack_pending) begin
      ack_seen_d = ack_sync_q[1];
      clrwait_d  = 1'b0;
      inflight_d = 1'b0;
    end

    // 2. Phản hồi từ DM; phản hồi không có giao dịch đang bay (mồ côi sau hủy) chỉ được căn lại pha
    if (!clrwait_q && rsp_pending) begin
      rsp_seen_d = rsp_sync_q[1];
      if (inflight_q) begin
        inflight_d = 1'b0;
        if (op_q == OpRead) data_d = rsp_data_q;
        if (rsp_resp_q == StatFailed) fail_evt = 1'b1;
        if (rsp_resp_q == StatBusy) busy_evt = 1'b1;
      end
    end

    // 3. Capture-DR
    if (capture_i) begin
      if (sel_idcode) idcode_sr_d = IdcodeValue;
      if (sel_dtmcs) begin
        dtmcs_sr_d = {14'd0, 1'b0, 1'b0, 1'b0, 3'(IdleCycles), err_q, 6'(AbitsWidth), 4'd1};
      end
      if (sel_dmi) begin
        // Đang đọc mà chưa có dữ liệu: trả "bận" (dính)
        if (inflight_q && op_q == OpRead) begin
          busy_evt = 1'b1;
          if (err_q == StatOk) cap_stat = StatBusy;
        end
        dmi_sr_d = {addr_q, data_q, cap_stat};
      end
      byp_d = 1'b0;
    end

    // 4. Shift-DR
    if (shift_i) begin
      if (sel_idcode) idcode_sr_d = {tdi_i, idcode_sr_q[31:1]};
      else if (sel_dtmcs) dtmcs_sr_d = {tdi_i, dtmcs_sr_q[31:1]};
      else if (sel_dmi) dmi_sr_d = {tdi_i, dmi_sr_q[DmiLen-1:1]};
      else byp_d = tdi_i;
    end

    // 5. Update-DR của DMI: phát yêu cầu mới
    if (update_i && sel_dmi && (dmi_sr_q[1:0] == OpRead || dmi_sr_q[1:0] == OpWrite)) begin
      if (err_q != StatOk) begin
        // trạng thái dính: bỏ qua lệnh
      end else if (inflight_q) begin
        busy_evt = 1'b1;
      end else begin
        addr_d     = dmi_sr_q[DmiLen-1:34];
        data_d     = dmi_sr_q[33:2];
        op_d       = dmi_sr_q[1:0];
        inflight_d = 1'b1;
        req_tog_d  = ~req_tog_q;
      end
    end

    // 6. Trạng thái dính: lỗi đầu tiên được giữ, "lỗi" thắng "bận" khi cùng chu kỳ
    if (err_q == StatOk) begin
      if (busy_evt) err_d = StatBusy;
      if (fail_evt) err_d = StatFailed;
    end

    // 7. DTMCS: dmireset xóa trạng thái dính; dmihardreset hủy giao dịch đang bay
    if (dtmcs_reset_wr) err_d = StatOk;
    if (dtmcs_hardreset_wr) begin
      err_d      = StatOk;
      op_d       = OpNop;
      inflight_d = 1'b1;
      clrwait_d  = 1'b1;
      clr_tog_d  = ~clr_tog_q;
    end
  end

  always_comb begin : p_tdo
    if (sel_idcode) tdo_o = idcode_sr_q[0];
    else if (sel_dtmcs) tdo_o = dtmcs_sr_q[0];
    else if (sel_dmi) tdo_o = dmi_sr_q[0];
    else tdo_o = byp_q;
  end

  always_ff @(posedge clk_tck_i or negedge rst_tck_ni) begin : p_scan_ff
    if (!rst_tck_ni) begin
      idcode_sr_q <= IdcodeValue;
      dtmcs_sr_q  <= '0;
      dmi_sr_q    <= '0;
      byp_q       <= 1'b0;
      addr_q      <= '0;
      data_q      <= '0;
      op_q        <= OpNop;
      err_q       <= StatOk;
      inflight_q  <= 1'b0;
      clrwait_q   <= 1'b0;
      req_tog_q   <= 1'b0;
      clr_tog_q   <= 1'b0;
      rsp_seen_q  <= 1'b0;
      ack_seen_q  <= 1'b0;
      rsp_sync_q  <= 2'b00;
      ack_sync_q  <= 2'b00;
    end else begin
      idcode_sr_q <= idcode_sr_d;
      dtmcs_sr_q  <= dtmcs_sr_d;
      dmi_sr_q    <= dmi_sr_d;
      byp_q       <= byp_d;
      addr_q      <= addr_d;
      data_q      <= data_d;
      op_q        <= op_d;
      err_q       <= err_d;
      inflight_q  <= inflight_d;
      clrwait_q   <= clrwait_d;
      req_tog_q   <= req_tog_d;
      clr_tog_q   <= clr_tog_d;
      rsp_seen_q  <= rsp_seen_d;
      ack_seen_q  <= ack_seen_d;
      rsp_sync_q  <= {rsp_sync_q[0], rsp_tog_q};
      ack_sync_q  <= {ack_sync_q[0], ack_tog_q};
    end
  end

  // ---------------------------------------------------------------------------
  // Miền Debug Module (clk_i)
  // ---------------------------------------------------------------------------
  typedef enum logic [2:0] {
    StIdle,
    StReq,
    StWait,
    StClr0,
    StClr1
  } dm_state_e;

  dm_state_e        dm_state_d;
  dm_state_e        dm_state_q;
  logic      [ 1:0] req_sync_q;
  logic      [ 1:0] clr_sync_q;
  logic             req_seen_d;
  logic             req_seen_q;
  logic             clr_seen_d;
  logic             clr_seen_q;
  logic             rsp_tog_d;
  logic             ack_tog_d;
  logic      [31:0] rsp_data_d;
  logic      [ 1:0] rsp_resp_d;
  logic             clr_evt;
  logic             dmi_rst_nd;

  assign clr_evt = (clr_sync_q[1] != clr_seen_q);

  always_comb begin : p_dm
    dm_state_d      = dm_state_q;
    req_seen_d      = req_seen_q;
    clr_seen_d      = clr_seen_q;
    rsp_tog_d       = rsp_tog_q;
    ack_tog_d       = ack_tog_q;
    rsp_data_d      = rsp_data_q;
    rsp_resp_d      = rsp_resp_q;
    dmi_rst_nd      = 1'b1;
    dmi_req_valid_o = 1'b0;

    if (clr_evt) begin
      // dmihardreset: bỏ giao dịch đang bay, xóa FIFO phản hồi của DM bằng xung dmi_rst_no
      dm_state_d = StClr0;
      clr_seen_d = clr_sync_q[1];
      dmi_rst_nd = 1'b0;
    end else begin
      unique case (dm_state_q)
        StIdle: begin
          if (req_sync_q[1] != req_seen_q) dm_state_d = StReq;
        end
        StReq: begin
          dmi_req_valid_o = 1'b1;
          if (dmi_req_ready_i) dm_state_d = StWait;
        end
        StWait: begin
          if (dmi_resp_valid_i) begin
            rsp_data_d = dmi_resp_data_i;
            rsp_resp_d = dmi_resp_resp_i;
            rsp_tog_d  = ~rsp_tog_q;
            req_seen_d = ~req_seen_q;
            dm_state_d = StIdle;
          end
        end
        StClr0:  dm_state_d = StClr1;
        StClr1: begin
          // sau 2 chu kỳ chờ, mọi toggle yêu cầu phát trước hủy đã sang miền này
          req_seen_d = req_sync_q[1];
          ack_tog_d  = ~ack_tog_q;
          dm_state_d = StIdle;
        end
        default: dm_state_d = StIdle;
      endcase
    end
  end

  // Luôn sẵn sàng nhận phản hồi; phản hồi mồ côi (sau khi hủy) bị bỏ ở StIdle
  assign dmi_resp_ready_o = 1'b1;
  assign dmi_req_addr_o   = addr_q;
  assign dmi_req_data_o   = data_q;
  assign dmi_req_op_o     = op_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin : p_dm_ff
    if (!rst_ni) begin
      dm_state_q <= StIdle;
      req_sync_q <= 2'b00;
      clr_sync_q <= 2'b00;
      req_seen_q <= 1'b0;
      clr_seen_q <= 1'b0;
      rsp_tog_q  <= 1'b0;
      ack_tog_q  <= 1'b0;
      rsp_data_q <= '0;
      rsp_resp_q <= StatOk;
      dmi_rst_no <= 1'b1;
    end else begin
      dm_state_q <= dm_state_d;
      req_sync_q <= {req_sync_q[0], req_tog_q};
      clr_sync_q <= {clr_sync_q[0], clr_tog_q};
      req_seen_q <= req_seen_d;
      clr_seen_q <= clr_seen_d;
      rsp_tog_q  <= rsp_tog_d;
      ack_tog_q  <= ack_tog_d;
      rsp_data_q <= rsp_data_d;
      rsp_resp_q <= rsp_resp_d;
      dmi_rst_no <= dmi_rst_nd;
    end
  end

endmodule
