// File: axi_mem_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Giao dịch ngẫu nhiên: địa chỉ, độ dài, kiểu burst, strobe, ID.
class axi_mem_random_corner_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_random_corner_seq)
  function new(string name = "axi_mem_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t;
    fill();
    repeat (150) begin
      t = mk(
          rnd_pct(
              50
          ),
          rnd_range(
              0, 4 * cfg.DepthWords + 64
          ),
          rnd_pct(
              70
          ) ? rnd_range(
              0, 7
          ) : rnd_range(
              0, 60
          ),
          rnd() & ((1 << cfg.IdWidth) - 1)
      );
      if (t.addr[11:2] + t.len >= 1024) t.addr[11:2] = 1023 - t.len;
      if (rnd_pct(10)) t.size = rnd_range(0, 1);
      if (t.len == 3 && rnd_pct(50)) t.burst = 0;
      foreach (t.strb[i]) t.strb[i] = rnd();
      go(t);
    end
  endtask
endclass
