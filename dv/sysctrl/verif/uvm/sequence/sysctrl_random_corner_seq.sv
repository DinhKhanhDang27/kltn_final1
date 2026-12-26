// File: sysctrl_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nguồn reset, chân vào, thanh ghi và reset nguồn ngẫu nhiên, so mô hình mỗi chu kỳ.
class sysctrl_random_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_random_corner_seq)
  function new(string name = "sysctrl_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a[6] = '{RESET_CAUSE, SOFT_RESET, SCRATCH0, SCRATCH1, CPU_CTRL, CLK_STATUS}, d;
    repeat (4) begin
      fork
        repeat (1500) begin
          cfg.ctrl_vif.wdt <= rnd_pct(3);
          cfg.ctrl_vif.ndm <= rnd_pct(3);
          cfg.ctrl_vif.pll <= rnd_pct(50);
          clk_n(1);
        end
        repeat (250) begin
          int unsigned k = rnd_range(0, 5);
          if (rnd_pct(50)) rd(a[k], d);
          else wr(a[k], a[k] == SOFT_RESET && rnd_pct(20) ? 32'hA5 : rnd(), 4'hF, 0, rnd_pct(50));
        end
      join
      cfg.ctrl_vif.do_reset(2);
    end
  endtask
endclass
