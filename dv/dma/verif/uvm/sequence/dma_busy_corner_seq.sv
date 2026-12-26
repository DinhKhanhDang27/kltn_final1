// File: dma_busy_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// START khi đang bận bị bỏ qua; đổi thanh ghi khi bận không ảnh hưởng lần đang chạy.
class dma_busy_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_busy_corner_seq)
  function new(string name = "dma_busy_corner_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t a = fill(32'h1000, 400), b = fill(32'h3000, 40);
    sink.ready_pct = 30;
    program_dma(32'h1000, 400);
    axi_wr(CTRL, 1);
    axi_rd_chk(STATUS, 1, "busy");
    axi_wr(SRC_ADDR, 32'h3000);
    axi_wr(LEN, 40);
    axi_wr(TUSER_LO, 7);
    axi_wr(CTRL, 1);
    wait_stop();
    clk_n(100);
    chk_msg(a);
    axi_rd_chk(BYTES_DONE, 400, "BYTES_DONE of first transfer");
    sbx.new_msg(32'h3000);
    axi_wr(CTRL, 1);
    wait_stop();
    chk_msg(b, {User[52:32], 32'd7});
  endtask
endclass
