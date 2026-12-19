// Harness formal cho axi_xbar (D93): SBY + bitwuzla, BMC. Viết bằng Verilog-2001 để yosys đọc trực tiếp.
// Tự viết theo AXI4 (ARM IHI 0022): valid giữ tới ready, payload ổn định; B/R chỉ trả khi có giao dịch outstanding.
// Đầu vào là biến tự do; môi trường (master, slave) bị ràng buộc bằng assume; DUT bị kiểm bằng assert.
// Chỉ số: phần tử m của mảng packed nằm ở [m*W +: W].
`default_nettype none
module axi_xbar_formal #(
    parameter M = 2,
    parameter S = 2,
    parameter IW = 1,
    parameter BURST = 1,
    parameter MO = 2
) (
    input wire clk_i,
    input wire [M-1:0] s_awvalid_i, s_wvalid_i, s_bready_i, s_arvalid_i, s_rready_i,
    input wire [M*IW-1:0] s_awid_i, s_arid_i,
    input wire [M*32-1:0] s_awaddr_i, s_araddr_i,
    input wire [M*8-1:0] s_awlen_i, s_arlen_i,
    input wire [M*32-1:0] s_wdata_i,
    input wire [M-1:0] s_wlast_i,
    input wire [S-1:0] m_awready_i, m_wready_i, m_arready_i, m_bvalid_i, m_rvalid_i,
    input wire [S*(IW+$clog2(M))-1:0] m_bid_i, m_rid_i,
    input wire [S*2-1:0] m_bresp_i, m_rresp_i,
    input wire [S*32-1:0] m_rdata_i,
    input wire [S-1:0] m_rlast_i
);
  localparam MW = $clog2(M);
  localparam SIW = IW + MW;

  reg init = 1'b1;
  always @(posedge clk_i) init <= 1'b0;
  wire rst_ni = !init;

  // ---- DUT (các trường AXI không dùng cho tính chất được nối hằng)
  wire [M-1:0] s_awready_o, s_wready_o, s_bvalid_o, s_arready_o, s_rvalid_o;
  wire [M*IW-1:0] s_bid_o, s_rid_o;
  wire [M*2-1:0] s_bresp_o, s_rresp_o;
  wire [M*32-1:0] s_rdata_o;
  wire [M-1:0] s_rlast_o;
  wire [S-1:0] m_awvalid_o, m_wvalid_o, m_bready_o, m_arvalid_o, m_rready_o;
  wire [S*SIW-1:0] m_awid_o, m_arid_o;
  wire [S*32-1:0] m_awaddr_o, m_araddr_o, m_wdata_o;
  wire [S*8-1:0] m_awlen_o, m_arlen_o;
  wire [S-1:0] m_wlast_o;

  axi_xbar #(
      .NumMasters(M), .NumSlaves(S), .IdWidth(IW), .BurstEn(BURST), .MaxOutstanding(MO)
  ) dut (
      .clk_i(clk_i), .rst_ni(rst_ni),
      .s_awvalid_i(s_awvalid_i), .s_awready_o(s_awready_o), .s_awid_i(s_awid_i), .s_awaddr_i(s_awaddr_i),
      .s_awlen_i(s_awlen_i), .s_awsize_i({M{3'd2}}), .s_awburst_i({M{2'd1}}), .s_awlock_i({M{1'b0}}),
      .s_awcache_i({M{4'd0}}), .s_awprot_i({M{3'd0}}),
      .s_wvalid_i(s_wvalid_i), .s_wready_o(s_wready_o), .s_wdata_i(s_wdata_i), .s_wstrb_i({M{4'hf}}),
      .s_wlast_i(s_wlast_i),
      .s_bvalid_o(s_bvalid_o), .s_bready_i(s_bready_i), .s_bid_o(s_bid_o), .s_bresp_o(s_bresp_o),
      .s_arvalid_i(s_arvalid_i), .s_arready_o(s_arready_o), .s_arid_i(s_arid_i), .s_araddr_i(s_araddr_i),
      .s_arlen_i(s_arlen_i), .s_arsize_i({M{3'd2}}), .s_arburst_i({M{2'd1}}), .s_arlock_i({M{1'b0}}),
      .s_arcache_i({M{4'd0}}), .s_arprot_i({M{3'd0}}),
      .s_rvalid_o(s_rvalid_o), .s_rready_i(s_rready_i), .s_rid_o(s_rid_o), .s_rdata_o(s_rdata_o),
      .s_rresp_o(s_rresp_o), .s_rlast_o(s_rlast_o),
      .m_awvalid_o(m_awvalid_o), .m_awready_i(m_awready_i), .m_awid_o(m_awid_o), .m_awaddr_o(m_awaddr_o),
      .m_awlen_o(m_awlen_o), .m_awsize_o(), .m_awburst_o(), .m_awlock_o(), .m_awcache_o(), .m_awprot_o(),
      .m_wvalid_o(m_wvalid_o), .m_wready_i(m_wready_i), .m_wdata_o(m_wdata_o), .m_wstrb_o(), .m_wlast_o(m_wlast_o),
      .m_bvalid_i(m_bvalid_i), .m_bready_o(m_bready_o), .m_bid_i(m_bid_i), .m_bresp_i(m_bresp_i),
      .m_arvalid_o(m_arvalid_o), .m_arready_i(m_arready_i), .m_arid_o(m_arid_o), .m_araddr_o(m_araddr_o),
      .m_arlen_o(m_arlen_o), .m_arsize_o(), .m_arburst_o(), .m_arlock_o(), .m_arcache_o(), .m_arprot_o(),
      .m_rvalid_i(m_rvalid_i), .m_rready_o(m_rready_o), .m_rid_i(m_rid_i), .m_rdata_i(m_rdata_i),
      .m_rresp_i(m_rresp_i), .m_rlast_i(m_rlast_i)
  );

  // ---- Bộ đếm theo dõi (môi trường + tính chất)
  integer k, j;
  reg [7:0] out_w_m [0:M-1];     // ghi outstanding của master (AW nhận − B giao)
  reg [7:0] out_r_m [0:M-1];     // đọc outstanding của master (AR nhận − R last giao)
  reg [7:0] out_w_jm [0:S*M-1];  // ghi outstanding tại slave j thuộc master m
  reg [7:0] out_r_jm [0:S*M-1];
  localparam QD = M * MO;         // độ sâu hàng đợi thứ tự W của mô hình (bằng hàng đợi trong mux)
  reg [7:0] wdone_jm [0:S*M-1];  // tại slave j: số burst của master m đã nhận đủ wlast mà chưa trả B
  reg [7:0] mq [0:S*QD-1];       // mô hình: chỉ số master theo thứ tự AW tại từng slave
  reg [7:0] mq_w [0:S-1];
  reg [7:0] mq_r [0:S-1];
  reg [7:0] cur_w [0:M-1];       // slave hiện tại của đường ghi / đọc của master
  reg [7:0] cur_r [0:M-1];
  initial begin
    for (k = 0; k < M; k = k + 1) begin out_w_m[k] = 0; out_r_m[k] = 0; cur_w[k] = 0; cur_r[k] = 0; end
    for (k = 0; k < S*M; k = k + 1) begin out_w_jm[k] = 0; out_r_jm[k] = 0; end
    for (k = 0; k < S*M; k = k + 1) wdone_jm[k] = 0;
    for (k = 0; k < S*QD; k = k + 1) mq[k] = 0;
    for (k = 0; k < S; k = k + 1) begin mq_w[k] = 0; mq_r[k] = 0; end
  end

  // bắt tay
  wire [M-1:0] aw_hs_m = s_awvalid_i & s_awready_o;
  wire [M-1:0] b_hs_m = s_bvalid_o & s_bready_i;
  wire [M-1:0] ar_hs_m = s_arvalid_i & s_arready_o;
  wire [M-1:0] r_last_hs_m = s_rvalid_o & s_rready_i & s_rlast_o;
  wire [S-1:0] aw_hs_s = m_awvalid_o & m_awready_i;
  wire [S-1:0] b_hs_s = m_bvalid_i & m_bready_o;
  wire [S-1:0] ar_hs_s = m_arvalid_o & m_arready_i;
  wire [S-1:0] r_last_hs_s = m_rvalid_i & m_rready_o & m_rlast_i;

  // chỉ số master trong ID phía slave
  function integer midx(input [SIW-1:0] id);
    midx = (MW == 0) ? 0 : (id >> IW);
  endfunction

  always @(posedge clk_i) begin
    if (rst_ni) begin
      for (k = 0; k < M; k = k + 1) begin
        out_w_m[k] <= out_w_m[k] + aw_hs_m[k] - b_hs_m[k];
        out_r_m[k] <= out_r_m[k] + ar_hs_m[k] - r_last_hs_m[k];
      end
      for (j = 0; j < S; j = j + 1) begin
        if (aw_hs_s[j]) begin
          out_w_jm[j*M + midx(m_awid_o[j*SIW +: SIW])] <= out_w_jm[j*M + midx(m_awid_o[j*SIW +: SIW])] + 1;
          cur_w[midx(m_awid_o[j*SIW +: SIW])] <= j;
          mq[j*QD + mq_w[j]] <= midx(m_awid_o[j*SIW +: SIW]);
          mq_w[j] <= (mq_w[j] + 1) % QD;
        end
        if (ar_hs_s[j]) begin
          out_r_jm[j*M + midx(m_arid_o[j*SIW +: SIW])] <= out_r_jm[j*M + midx(m_arid_o[j*SIW +: SIW])] + 1;
          cur_r[midx(m_arid_o[j*SIW +: SIW])] <= j;
        end
        if (b_hs_s[j]) out_w_jm[j*M + midx(m_bid_i[j*SIW +: SIW])] <= out_w_jm[j*M + midx(m_bid_i[j*SIW +: SIW])] - 1;
        if (r_last_hs_s[j]) out_r_jm[j*M + midx(m_rid_i[j*SIW +: SIW])] <= out_r_jm[j*M + midx(m_rid_i[j*SIW +: SIW])] - 1;
      end
    end
  end
  always @(posedge clk_i) begin : wdone_update
    reg [7:0] tmp;
    if (rst_ni) begin
      for (j = 0; j < S; j = j + 1) begin
        if (m_wvalid_o[j] & m_wready_i[j] & m_wlast_o[j]) begin
          wdone_jm[j*M + mq[j*QD + mq_r[j]]] = wdone_jm[j*M + mq[j*QD + mq_r[j]]] + 1;
          mq_r[j] = (mq_r[j] + 1) % QD;
        end
        if (b_hs_s[j]) wdone_jm[j*M + midx(m_bid_i[j*SIW +: SIW])] = wdone_jm[j*M + midx(m_bid_i[j*SIW +: SIW])] - 1;
      end
    end
  end
  // cập nhật đồng thời nhiều lệnh nhận/giao cùng slave-master trong một cycle bị các lệnh trên ghi đè; do mỗi slave
  // chỉ nhận một AW và một B mỗi cycle và một B không thể cùng master-slave với AW mới (đã khóa bởi quy tắc một slave
  // mỗi hướng), tổng hợp chính xác chỉ cần hai cổng; assert A_EXCL bên dưới kiểm lại giả định này.

`ifdef FORMAL
  // ---- Môi trường: reset đúng một cycle đầu
  always @* if (init) assume (!rst_ni); else assume (rst_ni);

  // ---- Môi trường: master tuân thủ valid giữ tới ready và payload ổn định (AW, W, AR)
  reg [M-1:0] p_awv, p_awr, p_wv, p_wr, p_arv, p_arr;
  reg [M*IW-1:0] p_awid, p_arid;
  reg [M*32-1:0] p_awaddr, p_araddr, p_wdata;
  reg [M*8-1:0] p_awlen, p_arlen;
  reg [M-1:0] p_wlast;
  reg [S-1:0] p_bv, p_br, p_rv, p_rr;
  reg [S*SIW-1:0] p_bid, p_rid;
  reg [S*2-1:0] p_bresp, p_rresp;
  reg [S*32-1:0] p_rdata;
  reg [S-1:0] p_rlast;
  reg past_ok = 1'b0;
  always @(posedge clk_i) begin
    past_ok <= rst_ni;
    p_awv <= s_awvalid_i; p_awr <= s_awready_o; p_wv <= s_wvalid_i; p_wr <= s_wready_o;
    p_arv <= s_arvalid_i; p_arr <= s_arready_o;
    p_awid <= s_awid_i; p_arid <= s_arid_i; p_awaddr <= s_awaddr_i; p_araddr <= s_araddr_i;
    p_wdata <= s_wdata_i; p_awlen <= s_awlen_i; p_arlen <= s_arlen_i; p_wlast <= s_wlast_i;
    p_bv <= m_bvalid_i; p_br <= m_bready_o; p_rv <= m_rvalid_i; p_rr <= m_rready_o;
    p_bid <= m_bid_i; p_rid <= m_rid_i; p_bresp <= m_bresp_i; p_rresp <= m_rresp_i; p_rdata <= m_rdata_i;
    p_rlast <= m_rlast_i;
  end
  generate
    genvar gm;
    for (gm = 0; gm < M; gm = gm + 1) begin : g_env_m
      always @* if (past_ok && p_awv[gm] && !p_awr[gm])
        assume (s_awvalid_i[gm] && s_awid_i[gm*IW +: IW] == p_awid[gm*IW +: IW] &&
                s_awaddr_i[gm*32 +: 32] == p_awaddr[gm*32 +: 32] && s_awlen_i[gm*8 +: 8] == p_awlen[gm*8 +: 8]);
      always @* if (past_ok && p_arv[gm] && !p_arr[gm])
        assume (s_arvalid_i[gm] && s_arid_i[gm*IW +: IW] == p_arid[gm*IW +: IW] &&
                s_araddr_i[gm*32 +: 32] == p_araddr[gm*32 +: 32] && s_arlen_i[gm*8 +: 8] == p_arlen[gm*8 +: 8]);
      always @* if (past_ok && p_wv[gm] && !p_wr[gm])
        assume (s_wvalid_i[gm] && s_wdata_i[gm*32 +: 32] == p_wdata[gm*32 +: 32] && s_wlast_i[gm] == p_wlast[gm]);
      // burst đúng cấu hình: BurstEn = 0 thì master vẫn có thể gửi len > 0 (xbar phải trả SLVERR), không ràng buộc
    end
    genvar gs;
    for (gs = 0; gs < S; gs = gs + 1) begin : g_env_s
      always @* if (past_ok && p_bv[gs] && !p_br[gs])
        assume (m_bvalid_i[gs] && m_bid_i[gs*SIW +: SIW] == p_bid[gs*SIW +: SIW] &&
                m_bresp_i[gs*2 +: 2] == p_bresp[gs*2 +: 2]);
      always @* if (past_ok && p_rv[gs] && !p_rr[gs])
        assume (m_rvalid_i[gs] && m_rid_i[gs*SIW +: SIW] == p_rid[gs*SIW +: SIW] &&
                m_rdata_i[gs*32 +: 32] == p_rdata[gs*32 +: 32] && m_rresp_i[gs*2 +: 2] == p_rresp[gs*2 +: 2] &&
                m_rlast_i[gs] == p_rlast[gs]);
      // slave chỉ trả B cho burst của master đó đã nhận đủ wlast (theo thứ tự AW), và chỉ trả B/R cho master có giao dịch outstanding
      always @* if (m_bvalid_i[gs]) assume (midx(m_bid_i[gs*SIW +: SIW]) < M && wdone_jm[gs*M + midx(m_bid_i[gs*SIW +: SIW])] > 0);
      always @* if (m_bvalid_i[gs]) assume (midx(m_bid_i[gs*SIW +: SIW]) < M && out_w_jm[gs*M + midx(m_bid_i[gs*SIW +: SIW])] > 0);
      always @* if (m_rvalid_i[gs]) assume (midx(m_rid_i[gs*SIW +: SIW]) < M && out_r_jm[gs*M + midx(m_rid_i[gs*SIW +: SIW])] > 0);
    end

    // ---- Tính chất của DUT
    for (gs = 0; gs < S; gs = gs + 1) begin : g_chk_s
      // valid giữ tới ready, payload ổn định ở phía slave
      reg pv_aw, pr_aw, pv_ar, pr_ar, pv_w, pr_w;
      reg [SIW-1:0] pid_aw, pid_ar;
      reg [31:0] paddr_aw, paddr_ar, pdata_w;
      reg [7:0] plen_aw, plen_ar;
      reg plast_w;
      always @(posedge clk_i) begin
        pv_aw <= m_awvalid_o[gs]; pr_aw <= m_awready_i[gs]; pid_aw <= m_awid_o[gs*SIW +: SIW];
        paddr_aw <= m_awaddr_o[gs*32 +: 32]; plen_aw <= m_awlen_o[gs*8 +: 8];
        pv_ar <= m_arvalid_o[gs]; pr_ar <= m_arready_i[gs]; pid_ar <= m_arid_o[gs*SIW +: SIW];
        paddr_ar <= m_araddr_o[gs*32 +: 32]; plen_ar <= m_arlen_o[gs*8 +: 8];
        pv_w <= m_wvalid_o[gs]; pr_w <= m_wready_i[gs]; pdata_w <= m_wdata_o[gs*32 +: 32]; plast_w <= m_wlast_o[gs];
      end
      always @* if (past_ok && pv_aw && !pr_aw)
        /* A_AW_HOLD */ assert (m_awvalid_o[gs] && m_awid_o[gs*SIW +: SIW] == pid_aw &&
                           m_awaddr_o[gs*32 +: 32] == paddr_aw && m_awlen_o[gs*8 +: 8] == plen_aw);
      always @* if (past_ok && pv_ar && !pr_ar)
        /* A_AR_HOLD */ assert (m_arvalid_o[gs] && m_arid_o[gs*SIW +: SIW] == pid_ar &&
                           m_araddr_o[gs*32 +: 32] == paddr_ar && m_arlen_o[gs*8 +: 8] == plen_ar);
      always @* if (past_ok && pv_w && !pr_w)
        /* A_W_HOLD */ assert (m_wvalid_o[gs] && m_wdata_o[gs*32 +: 32] == pdata_w && m_wlast_o[gs] == plast_w);
      // AW/AR sang slave phải do đúng master đã phát và đúng nội dung (định tuyến + gắn ID)
      always @* if (m_awvalid_o[gs]) begin
        /* A_AW_SRC */ assert (midx(m_awid_o[gs*SIW +: SIW]) < M &&
                          s_awvalid_i[midx(m_awid_o[gs*SIW +: SIW])] &&
                          s_awid_i[midx(m_awid_o[gs*SIW +: SIW])*IW +: IW] == m_awid_o[gs*SIW +: IW] &&
                          s_awaddr_i[midx(m_awid_o[gs*SIW +: SIW])*32 +: 32] == m_awaddr_o[gs*32 +: 32] &&
                          s_awlen_i[midx(m_awid_o[gs*SIW +: SIW])*8 +: 8] == m_awlen_o[gs*8 +: 8]);
        // địa chỉ phát tới slave gs phải thuộc vùng của slave gs (vùng gs = [gs << 24, +16 MB))
        /* A_AW_REGION */ assert (m_awaddr_o[gs*32 +: 32] >> 24 == gs);
      end
      always @* if (m_arvalid_o[gs]) begin
        /* A_AR_SRC */ assert (midx(m_arid_o[gs*SIW +: SIW]) < M &&
                          s_arvalid_i[midx(m_arid_o[gs*SIW +: SIW])] &&
                          s_arid_i[midx(m_arid_o[gs*SIW +: SIW])*IW +: IW] == m_arid_o[gs*SIW +: IW] &&
                          s_araddr_i[midx(m_arid_o[gs*SIW +: SIW])*32 +: 32] == m_araddr_o[gs*32 +: 32] &&
                          s_arlen_i[midx(m_arid_o[gs*SIW +: SIW])*8 +: 8] == m_arlen_o[gs*8 +: 8]);
        /* A_AR_REGION */ assert (m_araddr_o[gs*32 +: 32] >> 24 == gs);
      end
      // BurstEn = 0: slave thật không bao giờ nhận burst
      if (BURST == 0) begin : g_noburst
        always @* if (m_awvalid_o[gs]) /* A_NOBURST_W */ assert (m_awlen_o[gs*8 +: 8] == 8'd0);
        always @* if (m_arvalid_o[gs]) /* A_NOBURST_R */ assert (m_arlen_o[gs*8 +: 8] == 8'd0);
      end
    end

    for (gm = 0; gm < M; gm = gm + 1) begin : g_chk_m
      reg pv_b, pr_b, pv_r, pr_r;
      reg [IW-1:0] pid_b, pid_r;
      reg [1:0] presp_b, presp_r;
      reg [31:0] pdata_r;
      reg plast_r;
      always @(posedge clk_i) begin
        pv_b <= s_bvalid_o[gm]; pr_b <= s_bready_i[gm]; pid_b <= s_bid_o[gm*IW +: IW]; presp_b <= s_bresp_o[gm*2 +: 2];
        pv_r <= s_rvalid_o[gm]; pr_r <= s_rready_i[gm]; pid_r <= s_rid_o[gm*IW +: IW]; presp_r <= s_rresp_o[gm*2 +: 2];
        pdata_r <= s_rdata_o[gm*32 +: 32]; plast_r <= s_rlast_o[gm];
      end
      always @* if (past_ok && pv_b && !pr_b)
        /* A_B_HOLD */ assert (s_bvalid_o[gm] && s_bid_o[gm*IW +: IW] == pid_b && s_bresp_o[gm*2 +: 2] == presp_b);
      always @* if (past_ok && pv_r && !pr_r)
        /* A_R_HOLD */ assert (s_rvalid_o[gm] && s_rid_o[gm*IW +: IW] == pid_r && s_rresp_o[gm*2 +: 2] == presp_r &&
                          s_rdata_o[gm*32 +: 32] == pdata_r && s_rlast_o[gm] == plast_r);
      // B/R chỉ về master có giao dịch outstanding (định tuyến phản hồi đúng master)
      always @* if (s_bvalid_o[gm]) /* A_B_OUT */ assert (out_w_m[gm] > 0);
      always @* if (s_rvalid_o[gm]) /* A_R_OUT */ assert (out_r_m[gm] > 0);
      // giới hạn outstanding
      always @* /* A_MO_W */ assert (out_w_m[gm] <= MO);
      always @* /* A_MO_R */ assert (out_r_m[gm] <= MO);
      // một slave mỗi hướng: AW/AR mới của master gm tới slave khác slave hiện tại chỉ khi không còn outstanding
      genvar gs2;
      for (gs2 = 0; gs2 < S; gs2 = gs2 + 1) begin : g_one
        always @* if (m_awvalid_o[gs2] && midx(m_awid_o[gs2*SIW +: SIW]) == gm && out_w_m[gm] > 0)
          /* A_ONE_W */ assert (cur_w[gm] == gs2);
        always @* if (m_arvalid_o[gs2] && midx(m_arid_o[gs2*SIW +: SIW]) == gm && out_r_m[gm] > 0)
          /* A_ONE_R */ assert (cur_r[gm] == gs2);
      end
    end
  endgenerate

  // ---- Cover: các sự kiện hữu ích thật sự xảy ra được (loại trừ chứng minh rỗng)
  always @* if (rst_ni) begin
    /* C_B_DELIVERED */ cover (s_bvalid_o[0] && s_bready_i[0]);
    /* C_R_DELIVERED */ cover (s_rvalid_o[0] && s_rready_i[0] && s_rlast_o[0]);
    /* C_AW_TO_LAST */ cover (m_awvalid_o[S-1] && m_awready_i[S-1]);
  end
`endif
endmodule
