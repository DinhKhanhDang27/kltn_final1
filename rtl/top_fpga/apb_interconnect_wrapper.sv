// =============================================================================
// apb_interconnect_wrapper.sv — mạng APB của SoC: cầu AXI4 → APB + bộ giải mã 4 KB (D83, D95)
//
// Tác giả: Phạm Chí Đạt. Chỉ gồm cầu axi_apb_bridge và bộ giải mã; ngoại vi đặt ở top_fpga.
// Vùng APB 1 MB (0x4000_0000): slot i = địa chỉ [15:12] = i (4 KB mỗi slot), địa chỉ [19:16] phải bằng 0.
// Slot không có ngoại vi, hoặc địa chỉ ngoài 64 KB, trả pready = 1, pslverr = 1 (không treo bus).
// Địa chỉ trong apb_req_o[i] giữ nguyên (đầy đủ 32 bit); reg_top của từng IP tự cắt các bit thấp.
// =============================================================================
module apb_interconnect_wrapper #(
    parameter int unsigned IdWidth  = 4,
    parameter int unsigned NumSlots = 16
) (
    input logic clk_i,
    input logic rst_ni,

    // ---- AXI4 slave (từ slave S3 của axi_interconnect)
    input  logic               s_awvalid_i,
    output logic               s_awready_o,
    input  logic [IdWidth-1:0] s_awid_i,
    input  logic [       31:0] s_awaddr_i,
    input  logic [        7:0] s_awlen_i,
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
    input  logic [        2:0] s_arprot_i,
    output logic               s_rvalid_o,
    input  logic               s_rready_i,
    output logic [IdWidth-1:0] s_rid_o,
    output logic [       31:0] s_rdata_o,
    output logic [        1:0] s_rresp_o,
    output logic               s_rlast_o,

    // ---- APB tới ngoại vi (mảng theo slot)
    output apb_pkg::apb_req_t [NumSlots-1:0] apb_req_o,
    input  apb_pkg::apb_rsp_t [NumSlots-1:0] apb_rsp_i
);

  import apb_pkg::*;

  if (NumSlots < 1 || NumSlots > 16) begin : g_bad_slots
    $error("apb_interconnect_wrapper: NumSlots must be in 1..16");
  end

  apb_req_t apb_req;
  apb_rsp_t apb_rsp;

  /* axi_apb_bridge AUTO_TEMPLATE (
       .apb_req_o (apb_req),
       .apb_rsp_i (apb_rsp),
     ); */
  axi_apb_bridge #(
      .IdWidth(IdWidth)
  ) u_bridge (
      /*AUTOINST*/
      // Outputs
      .s_awready_o  (s_awready_o),
      .s_wready_o  (s_wready_o),
      .s_bvalid_o  (s_bvalid_o),
      .s_bid_o   (s_bid_o[IdWidth-1:0]),
      .s_bresp_o  (s_bresp_o[1:0]),
      .s_arready_o  (s_arready_o),
      .s_rvalid_o  (s_rvalid_o),
      .s_rid_o   (s_rid_o[IdWidth-1:0]),
      .s_rdata_o  (s_rdata_o[31:0]),
      .s_rresp_o  (s_rresp_o[1:0]),
      .s_rlast_o  (s_rlast_o),
      .apb_req_o  (apb_req),   // Templated
      // Inputs
      .clk_i   (clk_i),
      .rst_ni   (rst_ni),
      .s_awvalid_i  (s_awvalid_i),
      .s_awid_i   (s_awid_i[IdWidth-1:0]),
      .s_awaddr_i  (s_awaddr_i[31:0]),
      .s_awlen_i  (s_awlen_i[7:0]),
      .s_awprot_i  (s_awprot_i[2:0]),
      .s_wvalid_i  (s_wvalid_i),
      .s_wdata_i  (s_wdata_i[31:0]),
      .s_wstrb_i  (s_wstrb_i[3:0]),
      .s_wlast_i  (s_wlast_i),
      .s_bready_i  (s_bready_i),
      .s_arvalid_i  (s_arvalid_i),
      .s_arid_i   (s_arid_i[IdWidth-1:0]),
      .s_araddr_i  (s_araddr_i[31:0]),
      .s_arlen_i  (s_arlen_i[7:0]),
      .s_arprot_i  (s_arprot_i[2:0]),
      .s_rready_i  (s_rready_i),
      .apb_rsp_i  (apb_rsp)
  );  // Templated


  // ---- Bộ giải mã: chọn slot theo địa chỉ; psel chỉ lên ở slot được chọn
  logic [3:0] slot;
  logic in_range;
  assign slot     = apb_req.paddr[15:12];
  assign in_range = (apb_req.paddr[19:16] == 4'h0) && (int'(slot) < NumSlots);

  apb_rsp_t err_rsp;
  assign err_rsp = '{pready: 1'b1, prdata: 32'h0, pslverr: 1'b1};

  for (genvar i = 0; i < NumSlots; i++) begin : g_slot
    always_comb begin
      apb_req_o[i]      = apb_req;
      apb_req_o[i].psel = apb_req.psel && in_range && (slot == 4'(i));
    end
  end

  always_comb begin
    apb_rsp = err_rsp;
    if (in_range) begin
      for (int i = 0; i < NumSlots; i++) begin
        if (slot == 4'(i)) apb_rsp = apb_rsp_i[i];
      end
    end
  end

  // Lỗi từ ngoại vi không tồn tại được trả như err_rsp: khi psel = 0 pready/prdata không ảnh hưởng cầu
  // (cầu chỉ lấy mẫu trong pha ACCESS).

endmodule
