// File: gpio_filter_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// N = 0 và 1, chuỗi nhiễu không cộng dồn, bật/tắt lọc giữa chừng, ngưỡng lớn.
class gpio_filter_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_filter_corner_seq)
  function new(string name = "gpio_filter_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(INTR_RISE_EN, '1);
    wr(FILTER_EN, 32'h1);
    for (int unsigned n = 0; n < 2; n++) begin
      wr(FILTER_CYCLES, n);
      pulse(1, 1);
      rd_chk(INTR_STATUS, 1, "one-cycle pulse accepted at N<=1");
      wr(INTR_STATUS, 1);
    end
    wr(FILTER_CYCLES, 4);
    repeat (20) pulse(1, 3, 1);
    pins(0, 10);
    rd_chk(INTR_STATUS, 0, "glitch train does not accumulate");
    pulse(32'h2, 2);
    rd_chk(INTR_STATUS, 2 & im(), "unfiltered pin independent");
    wr(INTR_STATUS, '1);
    pins(1, 12);
    wr(INTR_STATUS, '1);
    repeat (3) begin
      wr(FILTER_EN, 0);
      wr(FILTER_EN, 1);
    end
    rd_chk(INTR_STATUS, 0, "no false edge when toggling the filter");
    pins(0, 12);
    wr(FILTER_CYCLES, 20'd70000);  // lớn hơn 16 bit
    pins(1, 69990);
    rd_chk(INTR_STATUS, 0, "large N not reached");
    pins(1, 40);
    rd_chk(INTR_STATUS, 1, "large N reached");
  endtask
endclass
