// File: dma_cluster_seq.sv
// Tác giả: Phạm Chí Đạt
// DMA chuyển một message 64 byte sang sha256_cluster, đọc digest qua APB.
class dma_cluster_seq extends dma_base_seq;
  `uvm_object_utils(dma_cluster_seq)
  function new(string name = "dma_cluster_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t m;
    bit [31:0] d;
    bit [255:0] dg;
    apb_rw(1, 32'h8, 1, d);
    m = fill(32'h4000, 64);
    program_dma(32'h4000, 64, {32'h1, 16'h7, 5'd0});
    axi_wr(CTRL, 1);
    d = 0;
    for (int i = 0; i < 300 && !d[31]; i++) begin
      clk_n(10);
      apb_rw(0, 32'h100, 0, d);
    end
    sb.chk_eq(d, 32'h8000_0007, "RES_META");
    for (int i = 0; i < 8; i++) apb_rw(0, 32'h120 + 4 * i, 0, dg[255-32*i-:32]);
    sb.chk_eq(dg, sha256_ref_pkg::sha256(m), "digest");
  endtask
endclass
