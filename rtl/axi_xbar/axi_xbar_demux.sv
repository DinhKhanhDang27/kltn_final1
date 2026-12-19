// =============================================================================
// axi_xbar_demux.sv — phía một master của axi_xbar: giải mã địa chỉ, chọn slave, giữ thứ tự (D93)
//
// - Giải mã AW/AR theo (SlaveBase, SlaveMask): trúng vùng i ⇔ (addr & ~SlaveMask[i*32+:32]) == SlaveBase[i*32+:32].
//   Không trúng → slave lỗi nội bộ với DECERR. BurstEn = 0 mà len ≠ 0 → slave lỗi với SLVERR.
// - Quy tắc thứ tự (D93): tại một thời điểm master chỉ có giao dịch outstanding tới MỘT slave cho mỗi hướng
//   (ghi, đọc); đổi slave thì chờ outstanding về 0. Nhờ vậy B/R về master chỉ đến từ slave hiện tại,
//   không cần bộ phân xử R/B, và W đi theo slave hiện tại (không cần FIFO chỉ số slave).
// - Tối đa MaxOutstanding giao dịch mỗi hướng. W chỉ được gửi sau khi AW tương ứng đã được nhận.
// Slave lỗi nội bộ có chỉ số NumSlaves.
// =============================================================================
module axi_xbar_demux
  import axi_xbar_pkg::*;
#(
    parameter int unsigned NumSlaves = 1,
    parameter int unsigned IdWidth = 1,
    parameter int unsigned MaxOutstanding = 1,
    parameter bit BurstEn = 1'b1,
    parameter logic [NumSlaves*32-1:0] SlaveBase = DefaultBase[NumSlaves*32-1:0],
    parameter logic [NumSlaves*32-1:0] SlaveMask = {NumSlaves{32'h00FF_FFFF}},
    localparam int unsigned AxWidth = IdWidth + AxFieldsWidth,
    localparam int unsigned BWidth = IdWidth + BFieldsWidth,
    localparam int unsigned RWidth = IdWidth + RFieldsWidth
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- phía master
    input  logic                    aw_valid_i,
    output logic                    aw_ready_o,
    input  logic [     AxWidth-1:0] aw_i,
    input  logic                    w_valid_i,
    output logic                    w_ready_o,
    input  logic [WBundleWidth-1:0] w_i,
    output logic                    b_valid_o,
    input  logic                    b_ready_i,
    output logic [      BWidth-1:0] b_o,
    input  logic                    ar_valid_i,
    output logic                    ar_ready_o,
    input  logic [     AxWidth-1:0] ar_i,
    output logic                    r_valid_o,
    input  logic                    r_ready_i,
    output logic [      RWidth-1:0] r_o,

    // ---- phía slave (bó AW/W/AR phát chung cho mọi slave, chỉ valid riêng từng slave)
    output logic [   NumSlaves-1:0]             m_aw_valid_o,
    input  logic [   NumSlaves-1:0]             m_aw_ready_i,
    output logic [     AxWidth-1:0]             m_aw_o,
    output logic [   NumSlaves-1:0]             m_w_valid_o,
    input  logic [   NumSlaves-1:0]             m_w_ready_i,
    output logic [WBundleWidth-1:0]             m_w_o,
    input  logic [   NumSlaves-1:0]             m_b_valid_i,
    output logic [   NumSlaves-1:0]             m_b_ready_o,
    input  logic [   NumSlaves-1:0][BWidth-1:0] m_b_i,
    output logic [   NumSlaves-1:0]             m_ar_valid_o,
    input  logic [   NumSlaves-1:0]             m_ar_ready_i,
    output logic [     AxWidth-1:0]             m_ar_o,
    input  logic [   NumSlaves-1:0]             m_r_valid_i,
    output logic [   NumSlaves-1:0]             m_r_ready_o,
    input  logic [   NumSlaves-1:0][RWidth-1:0] m_r_i
);

  localparam int unsigned SelWidth = $clog2(NumSlaves + 1);
  localparam int unsigned CntWidth = $clog2(MaxOutstanding + 1);

  // ---- Giải mã
  logic [SelWidth-1:0] aw_sel, ar_sel;
  logic [1:0] aw_resp, ar_resp;

  function automatic logic hit(input logic [31:0] addr, input int unsigned i);
    return (addr & ~SlaveMask[i*32+:32]) == SlaveBase[i*32+:32];
  endfunction

  logic [31:0] aw_addr, ar_addr;
  logic [7:0] aw_len, ar_len;
  assign aw_addr = aw_i[AxAddrLo+:32];
  assign aw_len  = aw_i[AxLenLo+:8];
  assign ar_addr = ar_i[AxAddrLo+:32];
  assign ar_len  = ar_i[AxLenLo+:8];

  always_comb begin
    aw_sel  = SelWidth'(NumSlaves);
    aw_resp = RespDecErr;
    for (int unsigned i = 0; i < NumSlaves; i++) begin
      if (hit(aw_addr, i)) aw_sel = SelWidth'(i);
    end
    // Trúng vùng nhưng BurstEn = 0 và len ≠ 0 → slave lỗi với SLVERR
    if (aw_sel != SelWidth'(NumSlaves) && !BurstEn && aw_len != 8'd0) begin
      aw_sel  = SelWidth'(NumSlaves);
      aw_resp = RespSlvErr;
    end
  end

  always_comb begin
    ar_sel  = SelWidth'(NumSlaves);
    ar_resp = RespDecErr;
    for (int unsigned i = 0; i < NumSlaves; i++) begin
      if (hit(ar_addr, i)) ar_sel = SelWidth'(i);
    end
    if (ar_sel != SelWidth'(NumSlaves) && !BurstEn && ar_len != 8'd0) begin
      ar_sel  = SelWidth'(NumSlaves);
      ar_resp = RespSlvErr;
    end
  end

  // ---- Slave lỗi nội bộ
  logic err_aw_valid, err_aw_ready, err_w_valid, err_w_ready, err_b_valid, err_b_ready;
  logic err_ar_valid, err_ar_ready, err_r_valid, err_r_ready, err_r_last;
  logic [IdWidth-1:0] err_b_id, err_r_id;
  logic [1:0] err_b_resp, err_r_resp;

  axi_xbar_err_slv #(
      .IdWidth(IdWidth),
      .Depth  (MaxOutstanding)
  ) u_err (
      .clk_i,
      .rst_ni,
      .aw_valid_i(err_aw_valid),
      .aw_ready_o(err_aw_ready),
      .aw_id_i   (aw_i[AxIdLo+:IdWidth]),
      .aw_resp_i (aw_resp),
      .w_valid_i (err_w_valid),
      .w_ready_o (err_w_ready),
      .w_last_i  (w_i[0]),
      .b_valid_o (err_b_valid),
      .b_ready_i (err_b_ready),
      .b_id_o    (err_b_id),
      .b_resp_o  (err_b_resp),
      .ar_valid_i(err_ar_valid),
      .ar_ready_o(err_ar_ready),
      .ar_id_i   (ar_i[AxIdLo+:IdWidth]),
      .ar_len_i  (ar_len),
      .ar_resp_i (ar_resp),
      .r_valid_o (err_r_valid),
      .r_ready_i (err_r_ready),
      .r_id_o    (err_r_id),
      .r_resp_o  (err_r_resp),
      .r_last_o  (err_r_last)
  );

  // ---- Đường ghi
  logic [CntWidth-1:0] cnt_w_q, wpend_q;
  logic [SelWidth-1:0] cur_w_q;
  logic aw_ok, aw_ready_sel, aw_hs, b_hs, w_hs_last, w_go;
  logic [NumSlaves:0] aw_ready_all, w_ready_all, b_valid_all;
  logic [NumSlaves:0][BWidth-1:0] b_all;

  assign aw_ok = (cnt_w_q != CntWidth'(MaxOutstanding)) && ((cnt_w_q == '0) || (aw_sel == cur_w_q));
  assign w_go = (wpend_q != '0);

  always_comb begin
    aw_ready_all = {err_aw_ready, m_aw_ready_i};
    w_ready_all  = {err_w_ready, m_w_ready_i};
    b_valid_all  = {err_b_valid, m_b_valid_i};
    b_all        = {{err_b_id, err_b_resp}, m_b_i};
  end

  assign aw_ready_sel = aw_ready_all[aw_sel];
  // ready phụ thuộc payload (địa chỉ) nên gate bằng valid: không để X từ payload chưa hợp lệ lan ra ready
  assign aw_ready_o = aw_valid_i && aw_ok && aw_ready_sel;
  assign aw_hs = aw_valid_i && aw_ready_o;
  assign m_aw_o = aw_i;

  always_comb begin
    for (int unsigned j = 0; j < NumSlaves; j++) begin
      m_aw_valid_o[j] = aw_valid_i && aw_ok && (aw_sel == SelWidth'(j));
      m_w_valid_o[j]  = w_valid_i && w_go && (cur_w_q == SelWidth'(j));
      m_b_ready_o[j]  = b_ready_i && (cnt_w_q != '0) && (cur_w_q == SelWidth'(j));
    end
    err_aw_valid = aw_valid_i && aw_ok && (aw_sel == SelWidth'(NumSlaves));
    err_w_valid  = w_valid_i && w_go && (cur_w_q == SelWidth'(NumSlaves));
    err_b_ready  = b_ready_i && (cnt_w_q != '0) && (cur_w_q == SelWidth'(NumSlaves));
  end

  assign m_w_o = w_i;
  assign w_ready_o = w_go && w_ready_all[cur_w_q];
  assign w_hs_last = w_valid_i && w_ready_o && w_i[0];

  assign b_valid_o = (cnt_w_q != '0) && b_valid_all[cur_w_q];
  assign b_o = b_all[cur_w_q];
  assign b_hs = b_valid_o && b_ready_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      cnt_w_q <= '0;
      wpend_q <= '0;
      cur_w_q <= '0;
    end else begin
      cnt_w_q <= cnt_w_q + CntWidth'(aw_hs) - CntWidth'(b_hs);
      wpend_q <= wpend_q + CntWidth'(aw_hs) - CntWidth'(w_hs_last);
      if (aw_hs) cur_w_q <= aw_sel;
    end
  end

  // ---- Đường đọc
  logic [CntWidth-1:0] cnt_r_q;
  logic [SelWidth-1:0] cur_r_q;
  logic ar_ok, ar_hs, r_hs_last;
  logic [NumSlaves:0] ar_ready_all, r_valid_all;
  logic [NumSlaves:0][RWidth-1:0] r_all;

  assign ar_ok = (cnt_r_q != CntWidth'(MaxOutstanding)) && ((cnt_r_q == '0) || (ar_sel == cur_r_q));

  always_comb begin
    ar_ready_all = {err_ar_ready, m_ar_ready_i};
    r_valid_all  = {err_r_valid, m_r_valid_i};
    r_all        = {{err_r_id, 32'd0, err_r_resp, err_r_last}, m_r_i};
  end

  assign ar_ready_o = ar_valid_i && ar_ok && ar_ready_all[ar_sel];
  assign ar_hs = ar_valid_i && ar_ready_o;
  assign m_ar_o = ar_i;

  always_comb begin
    for (int unsigned j = 0; j < NumSlaves; j++) begin
      m_ar_valid_o[j] = ar_valid_i && ar_ok && (ar_sel == SelWidth'(j));
      m_r_ready_o[j]  = r_ready_i && (cnt_r_q != '0) && (cur_r_q == SelWidth'(j));
    end
    err_ar_valid = ar_valid_i && ar_ok && (ar_sel == SelWidth'(NumSlaves));
    err_r_ready  = r_ready_i && (cnt_r_q != '0) && (cur_r_q == SelWidth'(NumSlaves));
  end

  assign r_valid_o = (cnt_r_q != '0) && r_valid_all[cur_r_q];
  assign r_o = r_all[cur_r_q];
  assign r_hs_last = r_valid_o && r_ready_i && r_o[0];

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      cnt_r_q <= '0;
      cur_r_q <= '0;
    end else begin
      cnt_r_q <= cnt_r_q + CntWidth'(ar_hs) - CntWidth'(r_hs_last);
      if (ar_hs) cur_r_q <= ar_sel;
    end
  end

endmodule
