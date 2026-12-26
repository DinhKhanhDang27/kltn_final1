// File: gpio_output_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lệnh đầu ra ngẫu nhiên sát nhau; mặt nạ 0 không đổi gì; reset khi đầu ra đang bật.
class gpio_output_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_output_corner_seq)
  function new(string name = "gpio_output_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] ops[4] = '{DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL};
    repeat (200) wr(ops[rnd_range(0, 3)], rnd(), 4'hF, 0, rnd_pct(70));
    wr(DATA_OUT, '1);
    wr(OUT_SET, 0);
    wr(OUT_CLR, 0);
    wr(OUT_TGL, 0);
    rd_chk(DATA_OUT_RB, sbx.omask, "zero mask keeps output");
    cfg.ctrl_vif.do_reset(2);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.gout, 0, "outputs low after reset");
  endtask
endclass
