// File: gpio_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Chân vào và APB ngẫu nhiên, reset giữa chừng, so mô hình mỗi chu kỳ.
class gpio_random_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_random_corner_seq)
  function new(string name = "gpio_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a[8] = '{
        INTR_RISE_EN,
        INTR_FALL_EN,
        INTR_EN,
        INTR_STATUS,
        FILTER_EN,
        FILTER_CYCLES,
        DATA_OUT,
        OUT_TGL
    };
    bit [31:0] d;
    int unsigned k;
    fork
      repeat (4000) begin
        if (rnd_pct(25)) cfg.ctrl_vif.gin <= rnd();
        clk_n(1);
      end
      repeat (600) begin
        k = rnd_range(0, 7);
        if (rnd_pct(60))
          wr(a[k], a[k] == FILTER_CYCLES ? rnd_range(0, 6) : rnd(), 4'hF, 0, rnd_pct(50));
        else rd(rnd_pct(50) ? DATA_IN : INTR_STATUS, d);
      end
    join
    cfg.ctrl_vif.do_reset(2);
    clk_n(20);
  endtask
endclass
