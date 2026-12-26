// File: dma_cluster_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Tích hợp DMA và sha256_cluster: digest đọc qua APB bằng SHA-256 của message trong bộ nhớ.
class dma_cluster_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_cluster_corner_seq)
  function new(string name = "dma_cluster_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned len[8] = '{1, 55, 56, 64, 119, 1000, 4096, 5000};
    bytes_t m;
    bit [31:0] d;
    bit [255:0] dg;
    apb_rw(1, 32'h8, 1, d);
    foreach (len[k]) begin
      m = fill(k[0] ? 32'h1F10 : 32'h4000, len[k]);
      program_dma(k[0] ? 32'h1F10 : 32'h4000, len[k], {32'h1000 + k, 16'(7 + k), 5'd0});
      axi_wr(CTRL, 1);
      d = 0;
      for (int i = 0; i < 3000 && !d[31]; i++) begin
        clk_n(10);
        apb_rw(0, 32'h100, 0, d);
      end
      sb.chk_eq(d, 32'h8000_0000 | (7 + k), "RES_META");
      apb_rw(0, 32'h104, 0, d);
      sb.chk_eq(d, 32'h1000 + k, "RES_FRAME_ID");
      apb_rw(0, 32'h108, 0, d);
      sb.chk_eq(d, len[k], "RES_LEN");
      for (int i = 0; i < 8; i++) apb_rw(0, 32'h120 + 4 * i, 0, dg[255-32*i-:32]);
      sb.chk_eq(dg, sha256_ref_pkg::sha256(m), $sformatf("digest of %0d bytes", len[k]));
    end
  endtask
endclass
