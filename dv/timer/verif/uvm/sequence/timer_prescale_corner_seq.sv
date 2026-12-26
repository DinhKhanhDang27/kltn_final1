// File: timer_prescale_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// div lớn nhất; hạ div khi bộ chia đang đếm có hiệu lực ngay; đổi div liên tục.
class timer_prescale_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_prescale_corner_seq)
  function new(string name = "timer_prescale_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a, b;
    wr(PRESCALE, 32'hFFFF_FFFF);
    rd_chk(PRESCALE, 32'hFFFF, "16-bit div");
    wr(TIMER0_CTRL, 1);
    clk_n(5000);
    rd_chk(TIMER0_COUNT, 0, "no tick yet at div 65535");
    fork
      clk_n(65536);
      rd(TIMER0_COUNT, a);
    join
    rd(TIMER0_COUNT, b);
    sb.chk_eq(b - a, 1, "one tick per 65536 clocks");
    clk_n(1000);
    wr(PRESCALE, 0);
    rd(TIMER0_COUNT, a);
    rd(TIMER0_COUNT, b);
    sb.chk_eq(b - a, 3, "new div takes effect at once");
    repeat (100) begin
      wr(PRESCALE, rnd_range(0, 7));
      rd(TIMER0_COUNT, a);
    end
  endtask
endclass
