// =============================================================================
// axi_mem.sv — bộ nhớ trên chip, slave AXI4 32 bit (BootROM và SRAM của SoC)
//
// Tự viết cho đồ án. Một mảng nhớ đồng bộ 32 bit × DepthWords, suy ra M9K (Cyclone IV E): một cổng ghi có byte enable,
// một cổng đọc có clock enable. Đọc và ghi độc lập, mỗi hướng một giao dịch tại một thời điểm, 1 word/cycle mỗi beat.
// - Hỗ trợ: AxBURST = INCR, AxSIZE = 2 (4 byte), AxLEN 0…255. Địa chỉ đầu không căn vẫn được (các beat sau căn word).
//   FIXED, WRAP và AxSIZE khác 2 bị từ chối: nhận đủ beat, không đổi bộ nhớ, trả SLVERR (đọc: dữ liệu 0).
// - ReadOnly = 1 (ROM): ghi không đổi bộ nhớ, B = SLVERR sau khi nhận đủ AW và W.
// - Địa chỉ beat ngoài vùng (địa chỉ[23:2] >= DepthWords): đọc trả 0, ghi bị bỏ, mã DECERR. Chỉ 24 bit thấp của địa chỉ
//   được dùng; chọn vùng theo bit cao là việc của axi_xbar. B mang mã lỗi đầu tiên gặp trong burst.
// - Kết thúc burst ghi theo AxLEN (không dựa vào WLAST). Burst không được vượt biên 4 KB (chuẩn AXI), khối không kiểm.
// - Ghi: awready khi không có giao dịch ghi và B không treo; wready = 1 trong lúc nhận W → 1 beat/cycle.
//   Đọc: R là thanh ghi đầu ra (độ trễ AR → R đầu tiên là 2 cycle); mảng nhớ chỉ tiến khi R rảnh hoặc rready = 1,
//   nên burst đọc cho 1 beat/cycle và giữ nguyên dữ liệu khi master chặn. rid, rresp, rlast đi cùng beat trong thanh ghi.
// - Đọc và ghi cùng word cùng cycle: dữ liệu đọc là cũ hoặc mới (không xác định, no_rw_check); AXI không định thứ tự
//   giữa kênh đọc và kênh ghi nên đây là hợp lệ.
// - valid/payload ở B và R chỉ phụ thuộc thanh ghi nội bộ nên ổn định tới khi ready.
// =============================================================================
module axi_mem #(
    parameter int unsigned DepthWords = 2048,
    parameter int unsigned IdWidth = 4,
    parameter bit ReadOnly = 1'b0,
    parameter string InitFile = ""
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- AXI4 slave
    input  logic               s_awvalid_i,
    output logic               s_awready_o,
    input  logic [IdWidth-1:0] s_awid_i,
    input  logic [       31:0] s_awaddr_i,
    input  logic [        7:0] s_awlen_i,
    input  logic [        2:0] s_awsize_i,
    input  logic [        1:0] s_awburst_i,
    input  logic               s_awlock_i,
    input  logic [        3:0] s_awcache_i,
    input  logic [        2:0] s_awprot_i,
    input  logic               s_wvalid_i,
    output logic               s_wready_o,
    input  logic [       31:0] s_wdata_i,
    input  logic [        3:0] s_wstrb_i,
    input  logic               s_wlast_i,
    output logic               s_bvalid_o,
    input  logic               s_bready_i,
    output logic [IdWidth-1:0] s_bid_o,
    output logic [        1:0] s_bresp_o,
    input  logic               s_arvalid_i,
    output logic               s_arready_o,
    input  logic [IdWidth-1:0] s_arid_i,
    input  logic [       31:0] s_araddr_i,
    input  logic [        7:0] s_arlen_i,
    input  logic [        2:0] s_arsize_i,
    input  logic [        1:0] s_arburst_i,
    input  logic               s_arlock_i,
    input  logic [        3:0] s_arcache_i,
    input  logic [        2:0] s_arprot_i,
    output logic               s_rvalid_o,
    input  logic               s_rready_i,
    output logic [IdWidth-1:0] s_rid_o,
    output logic [       31:0] s_rdata_o,
    output logic [        1:0] s_rresp_o,
    output logic               s_rlast_o
);

  localparam logic [1:0] RespOkay = 2'b00;
  localparam logic [1:0] RespSlvErr = 2'b10;
  localparam logic [1:0] RespDecErr = 2'b11;
  localparam logic [1:0] BurstIncr = 2'b01;
  localparam logic [2:0] SizeWord = 3'd2;
  localparam int unsigned IdxBits = 22;  // địa chỉ[23:2]
  localparam int unsigned AddrBits = (DepthWords > 1) ? $clog2(DepthWords) : 1;

  // ---- mảng nhớ: bốn mảng 8 bit (một mảng mỗi byte), ghi đồng bộ có byte enable, đọc đồng bộ có enable.
  // Quartus chỉ suy ra M9K có byte enable từ dạng này; mảng 32 bit ghi từng lát cắt byte không được nhận ra
  // (tổng hợp chạy rất lâu và tạo mảng flop).
  (* ramstyle = "M9K, no_rw_check" *) logic [7:0] mem0[DepthWords];
  (* ramstyle = "M9K, no_rw_check" *) logic [7:0] mem1[DepthWords];
  (* ramstyle = "M9K, no_rw_check" *) logic [7:0] mem2[DepthWords];
  (* ramstyle = "M9K, no_rw_check" *) logic [7:0] mem3[DepthWords];

  // Nội dung sau cấp nguồn: InitFile (một word 32 bit mỗi dòng) nếu có; rỗng thì không khởi tạo (không xác định,
  // X trong mô phỏng). Quartus giới hạn vòng lặp hằng 5000 lần nên InitFile chỉ dùng được với DepthWords <= 5000.
  logic [31:0] init_words[DepthWords];
  initial begin
    if (InitFile != "") begin
      $readmemh(InitFile, init_words);
      for (int unsigned i = 0; i < DepthWords; i++) begin
        {mem3[i], mem2[i], mem1[i], mem0[i]} = init_words[i];
      end
    end
  end

  // ---- ghi
  logic wr_active_q, bvalid_q;
  logic [IdWidth-1:0] bid_q;
  logic [1:0] bresp_q, w_err_q, w_beat_resp;
  logic [21:0] waddr_q;
  logic [ 7:0] wcnt_q;
  logic aw_hs, w_hs, w_in_range, mem_we, w_unsupported;

  assign w_unsupported = (s_awburst_i != BurstIncr) || (s_awsize_i != SizeWord);
  assign aw_hs = s_awvalid_i && s_awready_o;
  assign w_hs = s_wvalid_i && s_wready_o;
  assign s_awready_o = !wr_active_q && !bvalid_q;
  assign s_wready_o = wr_active_q;
  assign s_bvalid_o = bvalid_q;
  assign s_bid_o = bid_q;
  assign s_bresp_o = bresp_q;

  assign w_in_range = ({1'b0, waddr_q} < (IdxBits + 1)'(DepthWords));
  always_comb begin
    if (w_err_q != RespOkay) w_beat_resp = w_err_q;
    else if (!w_in_range) w_beat_resp = RespDecErr;
    else w_beat_resp = RespOkay;
  end
  assign mem_we = w_hs && (w_beat_resp == RespOkay);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      wr_active_q <= 1'b0;
      bvalid_q    <= 1'b0;
      bid_q       <= '0;
      bresp_q     <= RespOkay;
      w_err_q     <= RespOkay;
      waddr_q     <= '0;
      wcnt_q      <= '0;
    end else begin
      if (aw_hs) begin
        wr_active_q <= 1'b1;
        bid_q       <= s_awid_i;
        bresp_q     <= RespOkay;
        waddr_q     <= s_awaddr_i[23:2];
        wcnt_q      <= s_awlen_i;
        w_err_q     <= (ReadOnly || w_unsupported) ? RespSlvErr : RespOkay;
      end
      if (w_hs) begin
        waddr_q <= waddr_q + 22'd1;
        wcnt_q  <= wcnt_q - 8'd1;
        if (bresp_q == RespOkay) bresp_q <= w_beat_resp;
        if (wcnt_q == 8'd0) begin
          wr_active_q <= 1'b0;
          bvalid_q    <= 1'b1;
        end
      end
      if (bvalid_q && s_bready_i) bvalid_q <= 1'b0;
    end
  end

  if (!ReadOnly) begin : g_write_port
    always_ff @(posedge clk_i) begin
      if (mem_we) begin
        if (s_wstrb_i[0]) mem0[waddr_q[AddrBits-1:0]] <= s_wdata_i[7:0];
        if (s_wstrb_i[1]) mem1[waddr_q[AddrBits-1:0]] <= s_wdata_i[15:8];
        if (s_wstrb_i[2]) mem2[waddr_q[AddrBits-1:0]] <= s_wdata_i[23:16];
        if (s_wstrb_i[3]) mem3[waddr_q[AddrBits-1:0]] <= s_wdata_i[31:24];
      end
    end
  end

  // ---- đọc
  logic rd_active_q, rvalid_q, rlast_q, rerr_q;
  logic [IdWidth-1:0] rid_issue_q, rid_q;
  logic [1:0] r_err_q, r_beat_resp, rresp_q;
  logic [21:0] raddr_q;
  logic [ 7:0] rcnt_q;
  logic [31:0] rdata_q;
  logic ar_hs, rd_adv, r_in_range, r_unsupported;

  assign r_unsupported = (s_arburst_i != BurstIncr) || (s_arsize_i != SizeWord);
  assign ar_hs = s_arvalid_i && s_arready_o;
  assign s_arready_o = !rd_active_q;
  assign rd_adv = !rvalid_q || s_rready_i;
  assign s_rvalid_o = rvalid_q;
  assign s_rid_o = rid_q;
  assign s_rdata_o = rerr_q ? 32'd0 : rdata_q;
  assign s_rresp_o = rresp_q;
  assign s_rlast_o = rlast_q;

  assign r_in_range = ({1'b0, raddr_q} < (IdxBits + 1)'(DepthWords));
  always_comb begin
    if (r_err_q != RespOkay) r_beat_resp = r_err_q;
    else if (!r_in_range) r_beat_resp = RespDecErr;
    else r_beat_resp = RespOkay;
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rd_active_q <= 1'b0;
      rvalid_q    <= 1'b0;
      rlast_q     <= 1'b0;
      rerr_q      <= 1'b0;
      rid_issue_q <= '0;
      rid_q       <= '0;
      r_err_q     <= RespOkay;
      rresp_q     <= RespOkay;
      raddr_q     <= '0;
      rcnt_q      <= '0;
    end else begin
      if (ar_hs) begin
        rd_active_q <= 1'b1;
        rid_issue_q <= s_arid_i;
        raddr_q     <= s_araddr_i[23:2];
        rcnt_q      <= s_arlen_i;
        r_err_q     <= r_unsupported ? RespSlvErr : RespOkay;
      end
      if (rd_adv) begin
        rvalid_q <= rd_active_q;
        if (rd_active_q) begin
          rid_q   <= rid_issue_q;
          rresp_q <= r_beat_resp;
          rerr_q  <= (r_beat_resp != RespOkay);
          rlast_q <= (rcnt_q == 8'd0);
          raddr_q <= raddr_q + 22'd1;
          rcnt_q  <= rcnt_q - 8'd1;
          if (rcnt_q == 8'd0) rd_active_q <= 1'b0;
        end
      end
    end
  end

  always_ff @(posedge clk_i) begin
    if (rd_adv) begin
      rdata_q <= {
        mem3[raddr_q[AddrBits-1:0]],
        mem2[raddr_q[AddrBits-1:0]],
        mem1[raddr_q[AddrBits-1:0]],
        mem0[raddr_q[AddrBits-1:0]]
      };
    end
  end

  // Trường AXI không dùng: lock, cache, prot, wlast, bit địa chỉ [31:24] (axi_xbar đã giải mã) và [1:0]
  // (địa chỉ word; byte nào được ghi do wstrb quyết định)
  logic unused_ok;
  assign unused_ok = ^{
    s_awlock_i, s_awcache_i, s_awprot_i, s_arlock_i, s_arcache_i, s_arprot_i, s_wlast_i,
    s_awaddr_i[31:24], s_awaddr_i[1:0], s_araddr_i[31:24], s_araddr_i[1:0]
  };

endmodule
