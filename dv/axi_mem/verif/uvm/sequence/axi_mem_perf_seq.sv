// File: axi_mem_perf_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst đọc và ghi một beat mỗi clock; beat đọc đầu sau AR 2 clock.
class axi_mem_perf_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_perf_seq)
  function new(string name = "axi_mem_perf_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t = mk(0, 0, 63);
    int unsigned n = 0, first = 0;
    burst_wr(0, 63);
    fork
      send(t);
      begin
        do @(posedge axi_vif.clk); while (!(axi_vif.arvalid && axi_vif.arready));
        while (!t.done && n < 500) begin
          @(posedge axi_vif.clk);
          n++;
          if (axi_vif.rvalid && first == 0) first = n;
          #1;
        end
      end
    join
    sbx.chk_read(t);
    sb.chk_eq(first, 2, "AR to first R latency");
    sb.chk_eq(n, 65, "64 beats back to back");
  endtask
endclass
