// =============================================================================
// dmi_axi.sv — Cầu DMI → AXI4 master theo tập con System Bus Access của Debug Spec 0.13.2 (D80, D108, D109)
//
// Tham chiếu: docs/ip/dmi_axi/dmi_axi_spec.md (BLK-DMIAXI-001); RISC-V External Debug Support 0.13.2
// (docs/references/specs/riscv-debug-spec-0.13.2.pdf) §3.12.1 dmstatus, §3.12.2 dmcontrol, §3.12.18 sbcs,
// §3.12.19 sbaddress0, §3.12.23 sbdata0.
//
// Nhận yêu cầu DMI (valid/ready, một yêu cầu mỗi lúc) từ sysdbg_dtm và phát giao dịch AXI4 một beat 32 bit lên
// crossbar (master M3). Thanh ghi:
//   0x10 dmcontrol  : bit 0 dmactive (= 0 thì khối SBA bị giữ ở giá trị reset); bit 1 ndmreset: ghi 1 (cùng
//                     dmactive = 1) phát xung 1 chu kỳ ndmreset_o rồi tự xóa (D92, khác spec: spec dùng mức)
//   0x11 dmstatus   : chỉ đọc, version = 2 (0.13), authenticated = 1
//   0x38 sbcs       : sbversion = 1, sbbusyerror (w1c), sbbusy, sbreadonaddr, sbaccess (chỉ 2 hợp lệ),
//                     sbautoincrement, sbreadondata, sberror (w1c), sbasize = 32, sbaccess32 = 1
//   0x39 sbaddress0 : ghi chốt địa chỉ; sbreadonaddr = 1 thì phát đọc ở địa chỉ mới
//   0x3C sbdata0    : ghi phát AXI write; đọc trả dữ liệu đã chốt, sbreadondata = 1 thì phát đọc kế tiếp
//   khác            : đọc 0, ghi bỏ qua
// Luật (theo spec): truy cập sbaddress0/sbdata0 khi sbbusy = 1 đặt sbbusyerror và không làm gì khác; khi
// sbbusyerror hoặc sberror khác 0 thì không phát giao dịch mới. Tự tăng địa chỉ 4 chỉ sau giao dịch bus thành
// công (đọc sbdata0 khi sbreadondata = 0 không phát bus nên không tăng). sberror: 4 sbaccess ≠ 2, 3 địa chỉ lệch,
// 2 DECERR, 7 SLVERR hoặc giao dịch bị hủy vì reset hệ thống.
//
// Miền reset: mọi flop dùng rst_ni (reset nguồn), nên cầu sống qua ndmreset. rst_sys_ni (reset hệ thống, đồng bộ
// clk_i) thấp thì các valid AXI bằng 0 và giao dịch đang bay bị hủy với sberror = 7, nên crossbar bị reset giữa
// chừng không làm cầu treo.
// =============================================================================
module dmi_axi #(
    parameter int unsigned IdWidth    = 4,
    parameter int unsigned AbitsWidth = 7
) (
    input logic clk_i,
    input logic rst_ni,
    input logic rst_sys_ni,

    // ---- DMI (nối vào sysdbg_dtm)
    input  logic                  dmi_req_valid_i,
    output logic                  dmi_req_ready_o,
    input  logic [AbitsWidth-1:0] dmi_req_addr_i,
    input  logic [          31:0] dmi_req_data_i,
    input  logic [           1:0] dmi_req_op_i,
    output logic                  dmi_resp_valid_o,
    input  logic                  dmi_resp_ready_i,
    output logic [          31:0] dmi_resp_data_o,
    output logic [           1:0] dmi_resp_resp_o,

    // ---- Yêu cầu reset hệ thống (tới SYSCTRL ndmreset_i)
    output logic ndmreset_o,

    // ---- AXI4 master (nối vào crossbar)
    output logic               m_awvalid_o,
    input  logic               m_awready_i,
    output logic [IdWidth-1:0] m_awid_o,
    output logic [       31:0] m_awaddr_o,
    output logic [        7:0] m_awlen_o,
    output logic [        2:0] m_awsize_o,
    output logic [        1:0] m_awburst_o,
    output logic [        2:0] m_awprot_o,
    output logic               m_wvalid_o,
    input  logic               m_wready_i,
    output logic [       31:0] m_wdata_o,
    output logic [        3:0] m_wstrb_o,
    output logic               m_wlast_o,
    input  logic               m_bvalid_i,
    output logic               m_bready_o,
    input  logic [        1:0] m_bresp_i,
    output logic               m_arvalid_o,
    input  logic               m_arready_i,
    output logic [IdWidth-1:0] m_arid_o,
    output logic [       31:0] m_araddr_o,
    output logic [        7:0] m_arlen_o,
    output logic [        2:0] m_arsize_o,
    output logic [        1:0] m_arburst_o,
    output logic [        2:0] m_arprot_o,
    input  logic               m_rvalid_i,
    output logic               m_rready_o,
    input  logic [       31:0] m_rdata_i,
    input  logic [        1:0] m_rresp_i
);

  // ---------------------------------------------------------------------------
  // Kiểm tham số
  // ---------------------------------------------------------------------------
  if (IdWidth < 1 || IdWidth > 8) begin : g_bad_id_width
    $error("dmi_axi: IdWidth must be in 1..8");
  end
  if (AbitsWidth != 7) begin : g_bad_abits
    $error("dmi_axi: AbitsWidth must be 7 (sbcs at 0x38 needs 7 address bits)");
  end

  // ---------------------------------------------------------------------------
  // Hằng số
  // ---------------------------------------------------------------------------
  localparam logic [AbitsWidth-1:0] AddrDmcontrol = AbitsWidth'(7'h10);
  localparam logic [AbitsWidth-1:0] AddrDmstatus = AbitsWidth'(7'h11);
  localparam logic [AbitsWidth-1:0] AddrSbcs = AbitsWidth'(7'h38);
  localparam logic [AbitsWidth-1:0] AddrSbaddress0 = AbitsWidth'(7'h39);
  localparam logic [AbitsWidth-1:0] AddrSbdata0 = AbitsWidth'(7'h3C);

  localparam logic [1:0] OpRead = 2'd1;
  localparam logic [1:0] OpWrite = 2'd2;

  localparam logic [2:0] SbAccess32 = 3'd2;
  localparam logic [2:0] SbErrNone = 3'd0;
  localparam logic [2:0] SbErrBadAddr = 3'd2;
  localparam logic [2:0] SbErrAlign = 3'd3;
  localparam logic [2:0] SbErrSize = 3'd4;
  localparam logic [2:0] SbErrOther = 3'd7;

  localparam logic [1:0] RespDecErr = 2'b11;

  // dmstatus: version = 2 (bit 3:0), authenticated = 1 (bit 7)
  localparam logic [31:0] DmstatusValue = 32'h0000_0082;

  // ---------------------------------------------------------------------------
  // FSM giao dịch bus
  // ---------------------------------------------------------------------------
  typedef enum logic [1:0] {
    StIdle,
    StWrite,  // AW và W phát (độc lập), chờ cả hai được nhận
    StWaitB,  // chờ B
    StRead    // AR phát, chờ R
  } state_e;

  state_e state_q, state_d;

  logic dmactive_q, dmactive_d;
  logic ndmreset_q, ndmreset_d;
  logic busyerr_q, busyerr_d;
  logic readonaddr_q, readonaddr_d;
  logic [2:0] access_q, access_d;
  logic autoinc_q, autoinc_d;
  logic readondata_q, readondata_d;
  logic [2:0] sberror_q, sberror_d;
  logic [31:0] addr_q, addr_d;
  logic [31:0] data_q, data_d;
  logic aw_done_q, aw_done_d;
  logic w_done_q, w_done_d;
  logic ar_done_q, ar_done_d;
  logic resp_valid_q, resp_valid_d;
  logic [31:0] resp_data_q, resp_data_d;

  // ---------------------------------------------------------------------------
  // Giải mã yêu cầu DMI
  // ---------------------------------------------------------------------------
  logic req_hs, req_wr, req_rd;
  logic busy;
  logic can_start;

  assign dmi_req_ready_o = !resp_valid_q;
  assign req_hs = dmi_req_valid_i && dmi_req_ready_o;
  assign req_wr = req_hs && (dmi_req_op_i == OpWrite);
  assign req_rd = req_hs && (dmi_req_op_i == OpRead);
  assign busy = (state_q != StIdle);
  assign can_start = dmactive_q && !busy && !busyerr_q && (sberror_q == SbErrNone);

  logic [31:0] sbcs_value;
  assign sbcs_value = {
    3'd1,  // sbversion
    6'd0,
    busyerr_q,
    busy,
    readonaddr_q,
    access_q,
    autoinc_q,
    readondata_q,
    sberror_q,
    7'd32,  // sbasize
    5'b00100  // sbaccess128/64/32/16/8: chỉ 32
  };

  logic [31:0] rd_value;
  always_comb begin
    unique case (dmi_req_addr_i)
      AddrDmcontrol:  rd_value = {30'd0, 1'b0, dmactive_q};
      AddrDmstatus:   rd_value = DmstatusValue;
      AddrSbcs:       rd_value = sbcs_value;
      AddrSbaddress0: rd_value = addr_q;
      AddrSbdata0:    rd_value = data_q;
      default:        rd_value = 32'd0;
    endcase
  end

  // ---------------------------------------------------------------------------
  // Bắt tay AXI
  // ---------------------------------------------------------------------------
  logic aw_hs, w_hs, b_hs, ar_hs, r_hs;
  assign aw_hs = m_awvalid_o && m_awready_i;
  assign w_hs  = m_wvalid_o && m_wready_i;
  assign b_hs  = m_bvalid_i && m_bready_o;
  assign ar_hs = m_arvalid_o && m_arready_i;
  assign r_hs  = m_rvalid_i && m_rready_o;

  // Mã sberror cho phản hồi lỗi của bus
  function automatic logic [2:0] resp_to_err(logic [1:0] resp);
    return (resp == RespDecErr) ? SbErrBadAddr : SbErrOther;
  endfunction

  // ---------------------------------------------------------------------------
  // Logic kế tiếp
  // ---------------------------------------------------------------------------
  logic start_rd, start_wr;
  logic [1:0] start_align;  // 2 bit thấp của địa chỉ giao dịch sắp phát

  always_comb begin
    state_d      = state_q;
    dmactive_d   = dmactive_q;
    ndmreset_d   = 1'b0;
    busyerr_d    = busyerr_q;
    readonaddr_d = readonaddr_q;
    access_d     = access_q;
    autoinc_d    = autoinc_q;
    readondata_d = readondata_q;
    sberror_d    = sberror_q;
    addr_d       = addr_q;
    data_d       = data_q;
    aw_done_d    = aw_done_q;
    w_done_d     = w_done_q;
    ar_done_d    = ar_done_q;
    resp_valid_d = resp_valid_q;
    resp_data_d  = resp_data_q;
    start_rd     = 1'b0;
    start_wr     = 1'b0;
    start_align  = addr_q[1:0];

    // ---- Phản hồi DMI: một chu kỳ sau yêu cầu, giữ tới khi được nhận
    if (resp_valid_q && dmi_resp_ready_i) resp_valid_d = 1'b0;
    if (req_hs) begin
      resp_valid_d = 1'b1;
      resp_data_d  = req_rd ? rd_value : 32'd0;
    end

    // ---- Hoàn tất giao dịch bus đang bay
    unique case (state_q)
      StWrite: begin
        if (aw_hs) aw_done_d = 1'b1;
        if (w_hs) w_done_d = 1'b1;
        if ((aw_done_q || aw_hs) && (w_done_q || w_hs)) state_d = StWaitB;
      end
      StWaitB: begin
        if (b_hs) begin
          state_d = StIdle;
          if (m_bresp_i[1]) sberror_d = resp_to_err(m_bresp_i);
          else if (autoinc_q) addr_d = addr_q + 32'd4;
        end
      end
      StRead: begin
        if (ar_hs) ar_done_d = 1'b1;
        if (r_hs) begin
          state_d = StIdle;
          if (m_rresp_i[1]) sberror_d = resp_to_err(m_rresp_i);
          else begin
            data_d = m_rdata_i;
            if (autoinc_q) addr_d = addr_q + 32'd4;
          end
        end
      end
      default: ;
    endcase

    // ---- Ghi thanh ghi qua DMI
    if (req_wr) begin
      unique case (dmi_req_addr_i)
        AddrDmcontrol: begin
          dmactive_d = dmi_req_data_i[0];
          ndmreset_d = dmi_req_data_i[0] && dmi_req_data_i[1];
        end
        AddrSbcs: begin
          if (dmactive_q) begin
            if (dmi_req_data_i[22]) busyerr_d = 1'b0;
            readonaddr_d = dmi_req_data_i[20];
            access_d     = dmi_req_data_i[19:17];
            autoinc_d    = dmi_req_data_i[16];
            readondata_d = dmi_req_data_i[15];
            sberror_d    = sberror_d & ~dmi_req_data_i[14:12];
          end
        end
        AddrSbaddress0: begin
          if (dmactive_q) begin
            if (busy) busyerr_d = 1'b1;
            else begin
              addr_d = dmi_req_data_i;
              if (readonaddr_q && can_start) begin
                start_rd = 1'b1;
                start_align = dmi_req_data_i[1:0];
              end
            end
          end
        end
        AddrSbdata0: begin
          if (dmactive_q) begin
            if (busy) busyerr_d = 1'b1;
            else if (can_start) begin
              data_d   = dmi_req_data_i;
              start_wr = 1'b1;
            end
          end
        end
        default: ;
      endcase
    end

    // ---- Đọc sbdata0 qua DMI
    if (req_rd && (dmi_req_addr_i == AddrSbdata0) && dmactive_q) begin
      if (busy) busyerr_d = 1'b1;
      else if (readondata_q && can_start) start_rd = 1'b1;
    end

    // ---- Bắt đầu giao dịch bus: kiểm cỡ rồi kiểm căn lề
    if (start_rd || start_wr) begin
      if (access_q != SbAccess32) sberror_d = SbErrSize;
      else if (start_align != 2'b00) sberror_d = SbErrAlign;
      else begin
        aw_done_d = 1'b0;
        w_done_d  = 1'b0;
        ar_done_d = 1'b0;
        if (start_wr) state_d = StWrite;
        else state_d = StRead;
      end
    end

    // ---- Reset hệ thống: hủy giao dịch đang bay
    if (!rst_sys_ni && busy) begin
      state_d   = StIdle;
      sberror_d = SbErrOther;
    end

    // ---- dmactive = 0: khối SBA về giá trị reset (giao dịch đang bay vẫn kết thúc, kết quả bỏ)
    if (!dmactive_q) begin
      busyerr_d    = 1'b0;
      readonaddr_d = 1'b0;
      access_d     = SbAccess32;
      autoinc_d    = 1'b0;
      readondata_d = 1'b0;
      sberror_d    = SbErrNone;
      addr_d       = 32'd0;
      data_d       = 32'd0;
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin : p_regs
    if (!rst_ni) begin
      state_q      <= StIdle;
      dmactive_q   <= 1'b0;
      ndmreset_q   <= 1'b0;
      busyerr_q    <= 1'b0;
      readonaddr_q <= 1'b0;
      access_q     <= SbAccess32;
      autoinc_q    <= 1'b0;
      readondata_q <= 1'b0;
      sberror_q    <= SbErrNone;
      addr_q       <= 32'd0;
      data_q       <= 32'd0;
      aw_done_q    <= 1'b0;
      w_done_q     <= 1'b0;
      ar_done_q    <= 1'b0;
      resp_valid_q <= 1'b0;
      resp_data_q  <= 32'd0;
    end else begin
      state_q      <= state_d;
      dmactive_q   <= dmactive_d;
      ndmreset_q   <= ndmreset_d;
      busyerr_q    <= busyerr_d;
      readonaddr_q <= readonaddr_d;
      access_q     <= access_d;
      autoinc_q    <= autoinc_d;
      readondata_q <= readondata_d;
      sberror_q    <= sberror_d;
      addr_q       <= addr_d;
      data_q       <= data_d;
      aw_done_q    <= aw_done_d;
      w_done_q     <= w_done_d;
      ar_done_q    <= ar_done_d;
      resp_valid_q <= resp_valid_d;
      resp_data_q  <= resp_data_d;
    end
  end

  // ---------------------------------------------------------------------------
  // Ngõ ra
  // ---------------------------------------------------------------------------
  assign dmi_resp_valid_o = resp_valid_q;
  assign dmi_resp_data_o  = resp_data_q;
  assign dmi_resp_resp_o  = 2'b00;
  assign ndmreset_o       = ndmreset_q;

  assign m_awid_o         = '0;
  assign m_awaddr_o       = addr_q;
  assign m_awlen_o        = 8'd0;
  assign m_awsize_o       = 3'd2;
  assign m_awburst_o      = 2'b01;
  assign m_awprot_o       = 3'b000;
  assign m_awvalid_o      = (state_q == StWrite) && !aw_done_q && rst_sys_ni;
  assign m_wvalid_o       = (state_q == StWrite) && !w_done_q && rst_sys_ni;
  assign m_wdata_o        = data_q;
  assign m_wstrb_o        = 4'hF;
  assign m_wlast_o        = 1'b1;
  assign m_bready_o       = (state_q == StWaitB) && rst_sys_ni;

  assign m_arid_o         = '0;
  assign m_araddr_o       = addr_q;
  assign m_arlen_o        = 8'd0;
  assign m_arsize_o       = 3'd2;
  assign m_arburst_o      = 2'b01;
  assign m_arprot_o       = 3'b000;
  assign m_arvalid_o      = (state_q == StRead) && !ar_done_q && rst_sys_ni;
  assign m_rready_o       = (state_q == StRead) && rst_sys_ni;

endmodule
