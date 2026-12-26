// File: axi_xbar_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lưu lượng ngẫu nhiên từ mọi master với valid/ready ngẫu nhiên, có địa chỉ trống.
class axi_xbar_random_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_random_corner_seq)
  function new(string name = "axi_xbar_random_corner_seq");
    super.new(name);
  endfunction

  task one_master(int m);
    bit [31:0] a;
    bit [ 7:0] len;
    repeat (25) begin
      len = (cfg.BurstEn && rnd_pct(50)) ? rnd_range(1, 20) : 0;
      if (rnd_pct(10)) wr_rd(m, 32'h9000_0000, len, 3);
      else begin
        a = (rnd_range(0, cfg.S - 1) << 24) | (m << 12) | (rnd_range(0, 1000) << 2);
        wr_rd(m, a, len);
      end
      clk_n(rnd_range(0, 3));
    end
  endtask

  task body();
    rates(60);
    all_masters();
  endtask
endclass
