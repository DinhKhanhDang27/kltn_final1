// =============================================================================
// prim_fifo_sync.sv — FIFO đồng bộ một clock, đầu ra first-word-fall-through (FWFT)
//
// Tự viết cho đồ án (D39: FIFO vào 4 KB cho từng lane của sha256_cluster). Không chép mã tham khảo.
//
// Giao tiếp (valid/ready, cùng quy ước AXI4-Stream: một lần truyền khi valid && ready):
//   - Ghi:  wvalid_i && wready_o. wready_o = 0 khi FIFO đầy.
//   - Đọc:  rvalid_o && rready_i. rdata_o có nghĩa khi rvalid_o = 1 (FWFT: phần tử đầu luôn ở đầu ra).
//   - clr_i: xóa đồng bộ, ưu tiên hơn ghi/đọc cùng cycle (con trỏ về 0 nên lần ghi cùng cycle bị bỏ).
//   - depth_o: số phần tử đang chứa (đã tính cả phần tử vừa ghi ở cycle trước).
//
// Bộ nhớ: mảng mem_q đọc trong khối clocked với ĐẦU RA ĐĂNG KÝ (rdata_q <= mem_q[rptr_d]) — kiểu
// "synchronous RAM" Intel khuyến nghị (UG-20175 §2.4.1.1) để Quartus suy ra khối M9K (Cyclone IV)
// thay vì dùng LE (1024 x 32 bit bằng LE sẽ tốn ~32k LE). Hành vi read-during-write trong mã là
// "old data" (UG-20175 §2.4.1.5) nên khớp phần cứng; thiết kế cũng không dựa vào nó (xem wptr_vis_q).
//
// Độ trễ ghi → đọc: một phần tử ghi ở cạnh clock E chỉ được báo rvalid_o từ sau cạnh E+1
// (2 cycle sau cạnh ghi, tính cả cycle chứa lần bắt tay ghi), để địa chỉ đọc không bao giờ được chốt
// cùng cạnh với lần ghi vào đúng ô đó. Thông lượng liên tục vẫn là 1 phần tử/cycle.
//
// Tham số: Width ≥ 1; Depth là lũy thừa của 2, ≥ 2 (kiểm tra lúc elaborate).
// =============================================================================
module prim_fifo_sync #(
    parameter int unsigned Width = 32,
    parameter int unsigned Depth = 16
) (
    input logic clk_i,
    input logic rst_ni,
    input logic clr_i,   // xóa đồng bộ

    // Ghi
    input  logic             wvalid_i,
    output logic             wready_o,
    input  logic [Width-1:0] wdata_i,

    // Đọc (FWFT)
    output logic             rvalid_o,
    input  logic             rready_i,
    output logic [Width-1:0] rdata_o,

    output logic [$clog2(Depth):0] depth_o  // 0..Depth
);

  // Số bit địa chỉ; con trỏ có thêm 1 bit "vòng" để phân biệt đầy/rỗng
  localparam int unsigned PtrWidth = $clog2(Depth);

  if (Depth < 2 || (Depth & (Depth - 1)) != 0) begin : g_bad_depth
    $error("prim_fifo_sync: parameter Depth must be a power of 2 and >= 2");
  end

  logic [PtrWidth:0] wptr_d, wptr_q;  // số phần tử đã ghi (mod 2*Depth)
  logic [PtrWidth:0] rptr_d, rptr_q;  // số phần tử đã đọc (mod 2*Depth)
  logic [PtrWidth:0] wptr_vis_q;  // wptr_q trễ 1 cycle: chỉ phần tử ghi ≥ 1 cycle trước mới "thấy"
  logic [Width-1:0] rdata_q;  // đầu ra bộ nhớ, đăng ký: phần tử tại rptr_q
  logic wr_en, rd_en;

  assign depth_o = wptr_q - rptr_q;
  assign wready_o = (depth_o != (PtrWidth + 1)'(Depth));
  assign rvalid_o = (rptr_q != wptr_vis_q);

  assign wr_en = wvalid_i && wready_o;
  assign rd_en = rvalid_o && rready_i;

  always_comb begin
    wptr_d = wptr_q;
    rptr_d = rptr_q;
    if (clr_i) begin
      wptr_d = '0;
      rptr_d = '0;
    end else begin
      if (wr_en) wptr_d = wptr_q + (PtrWidth + 1)'(1);
      if (rd_en) rptr_d = rptr_q + (PtrWidth + 1)'(1);
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      wptr_q     <= '0;
      rptr_q     <= '0;
      wptr_vis_q <= '0;
    end else begin
      wptr_q     <= wptr_d;
      rptr_q     <= rptr_d;
      wptr_vis_q <= clr_i ? '0 : wptr_q;
    end
  end

  logic [Width-1:0] mem_q[Depth];

  // Ghi và đọc cùng khối clocked: đọc "old data" khi cùng địa chỉ cùng cạnh clock (khớp M9K, không cần
  // mạch bù read-during-write). Địa chỉ đọc là con trỏ đọc KẾ TIẾP (rptr_d) nên rdata_q luôn là phần
  // tử tại rptr_q (FWFT). Không reset: rdata_o chỉ có nghĩa khi rvalid_o = 1.
  always_ff @(posedge clk_i) begin
    if (wr_en) mem_q[wptr_q[PtrWidth-1:0]] <= wdata_i;
    rdata_q <= mem_q[rptr_d[PtrWidth-1:0]];
  end

  assign rdata_o = rdata_q;

endmodule
