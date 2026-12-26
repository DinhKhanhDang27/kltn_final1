// File: axi_mem_parallel_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc và ghi 256 beat cùng lúc ở hai vùng, không nối tiếp nhau.
class axi_mem_parallel_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_parallel_corner_seq)
  function new(string name = "axi_mem_parallel_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item w = mk(1, 0, 255), r = mk(0, 32'h400, 255);
    int unsigned n = 0;
    burst_wr(32'h400, 255);
    fork
      send(w);
      send(r);
    join
    while (!(w.done && r.done) && n < 1000) begin
      clk_n(1);
      n++;
    end
    sbx.chk_write(w);
    sbx.chk_read(r);
    sb.chk(n < 300, $sformatf("both bursts done in %0d clocks", n));
  endtask
endclass
