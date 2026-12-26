// File: obi_axi_bridge_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lỗi xen kẽ thành công: err_o không dính sang giao dịch sau.
class obi_axi_bridge_error_corner_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_error_corner_seq)
  function new(string name = "obi_axi_bridge_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a;
    for (int i = 0; i < 4; i++) mem.err_resp[(32'h200>>2)+2*i] = i[0] ? 2 : 3;
    repeat (50) begin
      a = 32'h200 + 4 * rnd_range(0, 7);
      if (rnd_pct(50)) wr(a, rnd(), 4'hF, !a[2]);
      else rd(a, mem.peek(a), !a[2]);
    end
    counts();
  endtask
endclass
