// File: obi_axi_bridge_single_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi byte-enable, địa chỉ 0 và lớn nhất, bộ nhớ nhận AW và W lệch nhau.
class obi_axi_bridge_single_corner_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_single_corner_seq)
  function new(string name = "obi_axi_bridge_single_corner_seq");
    super.new(name);
  endfunction

  task body();
    mem.poke(32'h40, 32'h1122_3344);
    for (int b = 0; b < 16; b++) begin
      mem.stall_aw = b[0];
      mem.stall_w  = !b[0];
      fork
        wr(32'h40, rnd(), 4'(b));
        begin
          clk_n(6);
          mem.stall_aw = 0;
          mem.stall_w  = 0;
        end
      join
      rd(32'h40, mem.peek(32'h40));
    end
    wr(0, 32'hDEAD_BEEF);
    rd(0, 32'hDEAD_BEEF);
    wr(32'hFFFF_FFFC, 32'h55AA_1234);
    rd(32'hFFFF_FFFC, 32'h55AA_1234);
    counts();
  endtask
endclass
