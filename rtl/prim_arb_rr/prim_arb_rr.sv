// =============================================================================
// prim_arb_rr.sv — bộ phân xử round-robin, tổ hợp ở đầu ra, có khóa và xác nhận
//
// Tự viết cho đồ án (D93: crossbar axi_xbar dùng cho AW/AR của từng slave và R/B của từng master).
//
// Giao tiếp:
//   - req_i[N]: yêu cầu của N bên.
//   - gnt_o[N] (one-hot hoặc 0), idx_o, vld_o: kết quả phân xử, tính tổ hợp từ req_i, lock_i và last_q.
//   - ack_i: bên dùng báo "lần cấp quyền này đã được dùng" (ví dụ valid && ready). Chỉ khi ack_i = 1
//     thì bên thắng được ghi nhớ làm last_q; lần phân xử kế bắt đầu từ last_q + 1 (vòng tròn).
//     Không có ack_i thì quyền cấp có thể đổi theo req_i nhưng thứ tự ưu tiên không tiến.
//   - lock_i: giữ quyền cho bên thắng gần nhất (last_q). Khi lock_i = 1 chỉ last_q được cấp, và chỉ
//     khi req_i[last_q] = 1; nếu bên đó hạ yêu cầu thì không ai được cấp (gnt_o = 0) cho tới khi lock_i = 0.
//     Dùng cho burst: lock_i = 1 từ cycle sau lần ack đầu tới hết cycle ack của beat cuối.
//
// Công bằng: khi mọi bên cùng yêu cầu liên tục và ack_i = 1 mỗi cycle, mỗi bên được cấp đúng 1 trong N lần;
// một bên yêu cầu liên tục chờ tối đa N - 1 lần cấp (không đói).
// Tham số: N trong 1…64 (kiểm tra lúc elaborate).
// =============================================================================
module prim_arb_rr #(
    parameter int unsigned N = 4,
    localparam int unsigned IdxW = (N > 1) ? $clog2(N) : 1
) (
    input logic clk_i,
    input logic rst_ni,

    input logic [N-1:0] req_i,
    input logic         lock_i,
    input logic         ack_i,

    output logic [   N-1:0] gnt_o,
    output logic [IdxW-1:0] idx_o,
    output logic            vld_o
);

  if (N < 1 || N > 64) begin : g_bad_n
    $error("prim_arb_rr: parameter N must be in 1..64");
  end

  // Bên thắng gần nhất; reset về N-1 để lần đầu bắt đầu từ bên 0
  logic [IdxW-1:0] last_q;

  always_comb begin
    gnt_o = '0;
    idx_o = '0;
    vld_o = 1'b0;
    if (lock_i) begin
      if (req_i[last_q]) begin
        gnt_o[last_q] = 1'b1;
        idx_o         = last_q;
        vld_o         = 1'b1;
      end
    end else begin
      for (int unsigned i = 0; i < N; i++) begin
        // k = (last_q + 1 + i) mod N, tính trong số nguyên rộng rồi cắt về IdxW bit
        if (!vld_o && req_i[(32'(last_q)+1+i)%N]) begin
          gnt_o[(32'(last_q)+1+i)%N] = 1'b1;
          idx_o                      = IdxW'((32'(last_q) + 1 + i) % N);
          vld_o                      = 1'b1;
        end
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) last_q <= IdxW'(N - 1);
    else if (ack_i && vld_o) last_q <= idx_o;
  end

endmodule
