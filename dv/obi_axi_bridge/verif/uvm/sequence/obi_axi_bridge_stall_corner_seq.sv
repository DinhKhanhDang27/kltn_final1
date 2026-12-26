// File: obi_axi_bridge_stall_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bộ nhớ chậm ngẫu nhiên: valid giữ tới ready, không mất và không lặp giao dịch.
class obi_axi_bridge_stall_corner_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_stall_corner_seq)
  function new(string name = "obi_axi_bridge_stall_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a, d;
    bit [31:0] q[16];
    mem.ready_pct = 30;
    mem.valid_pct = 30;
    repeat (60) begin
      a = 32'h300 + 4 * rnd_range(0, 15);
      d = rnd();
      wr(a, d);
      rd(a, d);
      clk_n(rnd_range(0, 2));
    end
    sbx.chk_eq(mem.n_wr, 60, "write count");
    sbx.chk_eq(mem.n_rd, 60, "read count");
    for (int i = 0; i < 16; i++) sbx.exp.push_back({1'b0, 32'h300 + 4 * i});
    obi.read_b2b(32'h300, 16, q);
    for (int i = 0; i < 16; i++)
      sbx.chk_eq(q[i], mem.peek(32'h300 + 4 * i), "request held while busy");
    counts();
  endtask
endclass
