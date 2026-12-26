// File: dma_reg_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi thiếu strobe, địa chỉ trống, burst vào thanh ghi: SLVERR và không đổi giá trị.
class dma_reg_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_reg_corner_seq)
  function new(string name = "dma_reg_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    axi_item t;
    axi_wr(SRC_ADDR, 32'h1111_2222);
    for (int s = 0; s < 15; s++) axi_wr(SRC_ADDR, 0, 2, 4'(s));
    axi_wr(32'h24, 0, 2);
    axi_rd(32'h3C, d, 2);
    for (int w = 0; w < 2; w++) begin
      t = mk(w[0], SRC_ADDR, 1);
      send(t);
      wait_done(t);
      sb.chk_eq(t.worst(), 2, "register burst rejected");
    end
    axi_rd_chk(SRC_ADDR, 32'h1111_2222, "SRC_ADDR unchanged");
  endtask
endclass
