// =============================================================================
// axi_xbar.sv — crossbar AXI4 NumMasters × NumSlaves, cấu hình hóa bằng tham số (D85, D90, D93)
//
// Tự viết cho đồ án. Địa chỉ và dữ liệu 32 bit. Mỗi master qua một axi_xbar_demux (giải mã, thứ tự,
// slave lỗi), mỗi slave qua một axi_xbar_mux (round-robin AW/AR, định tuyến W/B/R). Hai nhóm cổng:
//   s_*  : phía master (crossbar là slave của các master), mảng theo chỉ số master;
//   m_*  : phía slave (crossbar là master của các slave), mảng theo chỉ số slave, ID rộng IdWidth + $clog2(NumMasters).
// Không diễn giải AxBURST/AxCACHE/AxPROT (chuyển tiếp), không hỗ trợ exclusive (AxLOCK chuyển tiếp, bỏ qua).
// Bản đồ địa chỉ: SlaveBase/SlaveMask; vùng i = {addr : (addr & ~SlaveMask[i*32+:32]) == SlaveBase[i*32+:32]},
// SlaveMask[i*32+:32] = kích thước vùng − 1 (dạng 2^k − 1), SlaveBase[i*32+:32] thẳng hàng theo kích thước.
// =============================================================================
module axi_xbar
  import axi_xbar_pkg::*;
#(
    parameter int unsigned NumMasters = 4,
    parameter int unsigned NumSlaves = 6,
    parameter int unsigned IdWidth = 4,
    parameter bit BurstEn = 1'b1,
    parameter int unsigned MaxOutstanding = 4,
    parameter logic [NumSlaves*32-1:0] SlaveBase = DefaultBase[NumSlaves*32-1:0],
    parameter logic [NumSlaves*32-1:0] SlaveMask = {NumSlaves{32'h00FF_FFFF}},
    localparam int unsigned MstWidth = $clog2(NumMasters),
    localparam int unsigned SlvIdWidth = IdWidth + MstWidth
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- phía master (s_*)
    input  logic [NumMasters-1:0]              s_awvalid_i,
    output logic [NumMasters-1:0]              s_awready_o,
    input  logic [NumMasters-1:0][IdWidth-1:0] s_awid_i,
    input  logic [NumMasters-1:0][       31:0] s_awaddr_i,
    input  logic [NumMasters-1:0][        7:0] s_awlen_i,
    input  logic [NumMasters-1:0][        2:0] s_awsize_i,
    input  logic [NumMasters-1:0][        1:0] s_awburst_i,
    input  logic [NumMasters-1:0]              s_awlock_i,
    input  logic [NumMasters-1:0][        3:0] s_awcache_i,
    input  logic [NumMasters-1:0][        2:0] s_awprot_i,
    input  logic [NumMasters-1:0]              s_wvalid_i,
    output logic [NumMasters-1:0]              s_wready_o,
    input  logic [NumMasters-1:0][       31:0] s_wdata_i,
    input  logic [NumMasters-1:0][        3:0] s_wstrb_i,
    input  logic [NumMasters-1:0]              s_wlast_i,
    output logic [NumMasters-1:0]              s_bvalid_o,
    input  logic [NumMasters-1:0]              s_bready_i,
    output logic [NumMasters-1:0][IdWidth-1:0] s_bid_o,
    output logic [NumMasters-1:0][        1:0] s_bresp_o,
    input  logic [NumMasters-1:0]              s_arvalid_i,
    output logic [NumMasters-1:0]              s_arready_o,
    input  logic [NumMasters-1:0][IdWidth-1:0] s_arid_i,
    input  logic [NumMasters-1:0][       31:0] s_araddr_i,
    input  logic [NumMasters-1:0][        7:0] s_arlen_i,
    input  logic [NumMasters-1:0][        2:0] s_arsize_i,
    input  logic [NumMasters-1:0][        1:0] s_arburst_i,
    input  logic [NumMasters-1:0]              s_arlock_i,
    input  logic [NumMasters-1:0][        3:0] s_arcache_i,
    input  logic [NumMasters-1:0][        2:0] s_arprot_i,
    output logic [NumMasters-1:0]              s_rvalid_o,
    input  logic [NumMasters-1:0]              s_rready_i,
    output logic [NumMasters-1:0][IdWidth-1:0] s_rid_o,
    output logic [NumMasters-1:0][       31:0] s_rdata_o,
    output logic [NumMasters-1:0][        1:0] s_rresp_o,
    output logic [NumMasters-1:0]              s_rlast_o,

    // ---- phía slave (m_*)
    output logic [NumSlaves-1:0]                 m_awvalid_o,
    input  logic [NumSlaves-1:0]                 m_awready_i,
    output logic [NumSlaves-1:0][SlvIdWidth-1:0] m_awid_o,
    output logic [NumSlaves-1:0][          31:0] m_awaddr_o,
    output logic [NumSlaves-1:0][           7:0] m_awlen_o,
    output logic [NumSlaves-1:0][           2:0] m_awsize_o,
    output logic [NumSlaves-1:0][           1:0] m_awburst_o,
    output logic [NumSlaves-1:0]                 m_awlock_o,
    output logic [NumSlaves-1:0][           3:0] m_awcache_o,
    output logic [NumSlaves-1:0][           2:0] m_awprot_o,
    output logic [NumSlaves-1:0]                 m_wvalid_o,
    input  logic [NumSlaves-1:0]                 m_wready_i,
    output logic [NumSlaves-1:0][          31:0] m_wdata_o,
    output logic [NumSlaves-1:0][           3:0] m_wstrb_o,
    output logic [NumSlaves-1:0]                 m_wlast_o,
    input  logic [NumSlaves-1:0]                 m_bvalid_i,
    output logic [NumSlaves-1:0]                 m_bready_o,
    input  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_bid_i,
    input  logic [NumSlaves-1:0][           1:0] m_bresp_i,
    output logic [NumSlaves-1:0]                 m_arvalid_o,
    input  logic [NumSlaves-1:0]                 m_arready_i,
    output logic [NumSlaves-1:0][SlvIdWidth-1:0] m_arid_o,
    output logic [NumSlaves-1:0][          31:0] m_araddr_o,
    output logic [NumSlaves-1:0][           7:0] m_arlen_o,
    output logic [NumSlaves-1:0][           2:0] m_arsize_o,
    output logic [NumSlaves-1:0][           1:0] m_arburst_o,
    output logic [NumSlaves-1:0]                 m_arlock_o,
    output logic [NumSlaves-1:0][           3:0] m_arcache_o,
    output logic [NumSlaves-1:0][           2:0] m_arprot_o,
    input  logic [NumSlaves-1:0]                 m_rvalid_i,
    output logic [NumSlaves-1:0]                 m_rready_o,
    input  logic [NumSlaves-1:0][SlvIdWidth-1:0] m_rid_i,
    input  logic [NumSlaves-1:0][          31:0] m_rdata_i,
    input  logic [NumSlaves-1:0][           1:0] m_rresp_i,
    input  logic [NumSlaves-1:0]                 m_rlast_i
);

  localparam int unsigned AxWidth = IdWidth + AxFieldsWidth;
  localparam int unsigned BWidth = IdWidth + BFieldsWidth;
  localparam int unsigned RWidth = IdWidth + RFieldsWidth;
  localparam int unsigned AxSlvWidth = AxWidth + MstWidth;
  localparam int unsigned BSlvWidth = BWidth + MstWidth;
  localparam int unsigned RSlvWidth = RWidth + MstWidth;

  // ---- Kiểm tham số lúc elaborate (REQ-CFG-001)
  if (NumMasters < 1 || NumMasters > 8) begin : g_bad_masters
    $error("axi_xbar: NumMasters must be in 1..8");
  end
  if (NumSlaves < 1 || NumSlaves > 16) begin : g_bad_slaves
    $error("axi_xbar: NumSlaves must be in 1..16");
  end
  if (IdWidth < 1 || IdWidth > 8) begin : g_bad_idwidth
    $error("axi_xbar: IdWidth must be in 1..8");
  end
  if (MaxOutstanding < 1 || MaxOutstanding > 16) begin : g_bad_outstanding
    $error("axi_xbar: MaxOutstanding must be in 1..16");
  end
  for (genvar i = 0; i < NumSlaves; i++) begin : g_chk_region
    localparam logic [31:0] BaseI = SlaveBase[i*32+:32];
    localparam logic [31:0] MaskI = SlaveMask[i*32+:32];
    // Mask dạng 2^k − 1, Base thẳng hàng theo Mask
    if (((MaskI + 32'd1) & MaskI) != 32'd0) begin : g_bad_mask
      $error("axi_xbar: SlaveMask must be of the form 2^k-1");
    end
    if ((BaseI & MaskI) != 32'd0) begin : g_bad_align
      $error("axi_xbar: SlaveBase must be aligned to SlaveMask");
    end
    for (genvar j = i + 1; j < NumSlaves; j++) begin : g_chk_overlap
      localparam logic [31:0] BaseJ = SlaveBase[j*32+:32];
      localparam logic [31:0] MaskJ = SlaveMask[j*32+:32];
      if (((BaseI ^ BaseJ) & ~(MaskI | MaskJ)) == 32'd0) begin : g_overlap
        $error("axi_xbar: address regions of two slaves overlap");
      end
    end
  end

  // ---- Bó tín hiệu và dây nối demux ↔ mux
  logic [NumMasters-1:0][AxWidth-1:0] dm_aw, dm_ar;
  logic [NumMasters-1:0][WBundleWidth-1:0] dm_w;
  logic [NumMasters-1:0][NumSlaves-1:0] dm_aw_v, dm_w_v, dm_ar_v;  // demux → mux: valid
  logic [NumMasters-1:0][NumSlaves-1:0] dm_b_r, dm_r_r;  // demux → mux: ready (B, R)
  logic [NumSlaves-1:0][NumMasters-1:0] mx_aw_r, mx_w_r, mx_ar_r;  // mux → demux: ready
  logic [NumSlaves-1:0][NumMasters-1:0] mx_b_v, mx_r_v;  // mux → demux: valid (B, R)
  logic [NumSlaves-1:0][BWidth-1:0] mx_b;
  logic [NumSlaves-1:0][RWidth-1:0] mx_r;

  // ---- Một demux cho mỗi master
  for (genvar m = 0; m < NumMasters; m++) begin : g_demux
    logic [BWidth-1:0] b;
    logic [RWidth-1:0] r;
    logic [NumSlaves-1:0] aw_ready, w_ready, ar_ready, b_valid, r_valid;
    logic [NumSlaves-1:0][BWidth-1:0] b_in;
    logic [NumSlaves-1:0][RWidth-1:0] r_in;

    for (genvar j = 0; j < NumSlaves; j++) begin : g_col
      assign aw_ready[j] = mx_aw_r[j][m];
      assign w_ready[j]  = mx_w_r[j][m];
      assign ar_ready[j] = mx_ar_r[j][m];
      assign b_valid[j]  = mx_b_v[j][m];
      assign r_valid[j]  = mx_r_v[j][m];
      assign b_in[j]     = mx_b[j];
      assign r_in[j]     = mx_r[j];
    end

    axi_xbar_demux #(
        .NumSlaves     (NumSlaves),
        .IdWidth       (IdWidth),
        .MaxOutstanding(MaxOutstanding),
        .BurstEn       (BurstEn),
        .SlaveBase     (SlaveBase),
        .SlaveMask     (SlaveMask)
    ) u_demux (
        .clk_i,
        .rst_ni,
        .aw_valid_i(s_awvalid_i[m]),
        .aw_ready_o(s_awready_o[m]),
        .aw_i({
          s_awid_i[m],
          s_awaddr_i[m],
          s_awlen_i[m],
          s_awsize_i[m],
          s_awburst_i[m],
          s_awlock_i[m],
          s_awcache_i[m],
          s_awprot_i[m]
        }),
        .w_valid_i(s_wvalid_i[m]),
        .w_ready_o(s_wready_o[m]),
        .w_i({s_wdata_i[m], s_wstrb_i[m], s_wlast_i[m]}),
        .b_valid_o(s_bvalid_o[m]),
        .b_ready_i(s_bready_i[m]),
        .b_o(b),
        .ar_valid_i(s_arvalid_i[m]),
        .ar_ready_o(s_arready_o[m]),
        .ar_i({
          s_arid_i[m],
          s_araddr_i[m],
          s_arlen_i[m],
          s_arsize_i[m],
          s_arburst_i[m],
          s_arlock_i[m],
          s_arcache_i[m],
          s_arprot_i[m]
        }),
        .r_valid_o(s_rvalid_o[m]),
        .r_ready_i(s_rready_i[m]),
        .r_o(r),
        .m_aw_valid_o(dm_aw_v[m]),
        .m_aw_ready_i(aw_ready),
        .m_aw_o(dm_aw[m]),
        .m_w_valid_o(dm_w_v[m]),
        .m_w_ready_i(w_ready),
        .m_w_o(dm_w[m]),
        .m_b_valid_i(b_valid),
        .m_b_ready_o(dm_b_r[m]),
        .m_b_i(b_in),
        .m_ar_valid_o(dm_ar_v[m]),
        .m_ar_ready_i(ar_ready),
        .m_ar_o(dm_ar[m]),
        .m_r_valid_i(r_valid),
        .m_r_ready_o(dm_r_r[m]),
        .m_r_i(r_in)
    );

    assign {s_bid_o[m], s_bresp_o[m]} = b;
    assign {s_rid_o[m], s_rdata_o[m], s_rresp_o[m], s_rlast_o[m]} = r;
  end

  // ---- Một mux cho mỗi slave
  for (genvar j = 0; j < NumSlaves; j++) begin : g_mux
    logic [NumMasters-1:0] aw_v, w_v, ar_v, b_r, r_r;
    logic [AxSlvWidth-1:0] aw_o, ar_o;
    logic [BSlvWidth-1:0] b_i;
    logic [RSlvWidth-1:0] r_i;
    logic [WBundleWidth-1:0] w_o;

    for (genvar m = 0; m < NumMasters; m++) begin : g_row
      assign aw_v[m] = dm_aw_v[m][j];
      assign w_v[m]  = dm_w_v[m][j];
      assign ar_v[m] = dm_ar_v[m][j];
      assign b_r[m]  = dm_b_r[m][j];
      assign r_r[m]  = dm_r_r[m][j];
    end

    axi_xbar_mux #(
        .NumMasters    (NumMasters),
        .IdWidth       (IdWidth),
        .MaxOutstanding(MaxOutstanding)
    ) u_mux (
        .clk_i,
        .rst_ni,
        .aw_valid_i  (aw_v),
        .aw_ready_o  (mx_aw_r[j]),
        .aw_i        (dm_aw),
        .w_valid_i   (w_v),
        .w_ready_o   (mx_w_r[j]),
        .w_i         (dm_w),
        .b_valid_o   (mx_b_v[j]),
        .b_ready_i   (b_r),
        .b_o         (mx_b[j]),
        .ar_valid_i  (ar_v),
        .ar_ready_o  (mx_ar_r[j]),
        .ar_i        (dm_ar),
        .r_valid_o   (mx_r_v[j]),
        .r_ready_i   (r_r),
        .r_o         (mx_r[j]),
        .m_aw_valid_o(m_awvalid_o[j]),
        .m_aw_ready_i(m_awready_i[j]),
        .m_aw_o      (aw_o),
        .m_w_valid_o (m_wvalid_o[j]),
        .m_w_ready_i (m_wready_i[j]),
        .m_w_o       (w_o),
        .m_b_valid_i (m_bvalid_i[j]),
        .m_b_ready_o (m_bready_o[j]),
        .m_b_i       (b_i),
        .m_ar_valid_o(m_arvalid_o[j]),
        .m_ar_ready_i(m_arready_i[j]),
        .m_ar_o      (ar_o),
        .m_r_valid_i (m_rvalid_i[j]),
        .m_r_ready_o (m_rready_o[j]),
        .m_r_i       (r_i)
    );

    assign {m_awid_o[j], m_awaddr_o[j], m_awlen_o[j], m_awsize_o[j], m_awburst_o[j],
            m_awlock_o[j], m_awcache_o[j], m_awprot_o[j]} = aw_o;
    assign {m_arid_o[j], m_araddr_o[j], m_arlen_o[j], m_arsize_o[j], m_arburst_o[j],
            m_arlock_o[j], m_arcache_o[j], m_arprot_o[j]} = ar_o;
    assign {m_wdata_o[j], m_wstrb_o[j], m_wlast_o[j]} = w_o;
    assign b_i = {m_bid_i[j], m_bresp_i[j]};
    assign r_i = {m_rid_i[j], m_rdata_i[j], m_rresp_i[j], m_rlast_i[j]};
  end

endmodule
