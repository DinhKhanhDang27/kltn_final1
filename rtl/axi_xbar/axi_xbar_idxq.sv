// =============================================================================
// axi_xbar_idxq.sv — hàng đợi FIFO nhỏ bằng thanh ghi, đọc đầu hàng tổ hợp (độ trễ 0 cycle)
//
// Dùng trong axi_xbar: FIFO chỉ số master ở mux (định tuyến kênh W theo thứ tự AW) và hàng đợi
// của slave lỗi. Không dùng prim_fifo_sync vì khối đó có độ trễ ghi → đọc 2 cycle và nhắm M9K (D93).
// Depth ≥ 1, không cần lũy thừa của 2. Ghi khi đầy và đọc khi rỗng bị bỏ.
// =============================================================================
module axi_xbar_idxq #(
    parameter int unsigned Width = 1,
    parameter int unsigned Depth = 1
) (
    input logic clk_i,
    input logic rst_ni,

    input logic             push_i,
    input logic [Width-1:0] push_data_i,
    input logic             pop_i,

    output logic [Width-1:0] head_o,
    output logic             empty_o,
    output logic             full_o
);

  localparam int unsigned CntWidth = $clog2(Depth + 1);
  localparam int unsigned PtrWidth = (Depth > 1) ? $clog2(Depth) : 1;

  if (Depth < 1) begin : g_bad_depth
    $error("axi_xbar_idxq: parameter Depth must be >= 1");
  end

  logic [Width-1:0] mem_q[Depth];
  logic [PtrWidth-1:0] wptr_q, rptr_q;
  logic [CntWidth-1:0] cnt_q;
  logic do_push, do_pop;

  assign empty_o = (cnt_q == '0);
  assign full_o  = (cnt_q == CntWidth'(Depth));
  assign head_o  = mem_q[rptr_q];
  assign do_push = push_i && !full_o;
  assign do_pop  = pop_i && !empty_o;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      wptr_q <= '0;
      rptr_q <= '0;
      cnt_q  <= '0;
      for (int unsigned i = 0; i < Depth; i++) mem_q[i] <= '0;
    end else begin
      if (do_push) begin
        mem_q[wptr_q] <= push_data_i;
        wptr_q <= (wptr_q == PtrWidth'(Depth - 1)) ? '0 : wptr_q + PtrWidth'(1);
      end
      if (do_pop) begin
        rptr_q <= (rptr_q == PtrWidth'(Depth - 1)) ? '0 : rptr_q + PtrWidth'(1);
      end
      cnt_q <= cnt_q + CntWidth'(do_push) - CntWidth'(do_pop);
    end
  end

endmodule
