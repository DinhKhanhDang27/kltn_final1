// File: obi_axi_bridge_single_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi rồi đọc lại từng word.
class obi_axi_bridge_single_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_single_seq)
  function new(string name = "obi_axi_bridge_single_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    for (int i = 0; i < 16; i++) begin
      d = rnd();
      wr(32'h2000_0000 + 4 * i, d);
      sbx.chk_eq(mem.peek(32'h2000_0000 + 4 * i), d, "memory content");
      rd(32'h2000_0000 + 4 * i, d);
    end
    counts();
  endtask
endclass
