// File: gpio_output_seq.sv
// Tác giả: Phạm Chí Đạt
// DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL và đọc lại.
class gpio_output_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_output_seq)
  function new(string name = "gpio_output_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] om = sbx.omask;
    wr(DATA_OUT, 32'h1234_5678);
    clk_n(2);
    sb.chk_eq(cfg.ctrl_vif.gout, 32'h1234_5678 & om, "DATA_OUT");
    wr(OUT_SET, 32'h0000_00FF);
    rd_chk(DATA_OUT_RB, 32'h1234_56FF & om, "OUT_SET");
    wr(OUT_CLR, 32'h0F0F_000F);
    rd_chk(DATA_OUT_RB, 32'h1030_56F0 & om, "OUT_CLR");
    wr(OUT_TGL, 32'hFFFF_FFFF);
    rd_chk(DATA_OUT_RB, ~32'h1030_56F0 & om, "OUT_TGL");
    rd_chk(CFG, (cfg.NumIn << 8) | cfg.NumOut, "CFG");
  endtask
endclass
