// File: gpio_edge_irq_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Xóa w1c quét quanh lúc sự kiện đến (sự kiện thắng); mặt nạ ngắt đổi khi cờ đang bật.
class gpio_edge_irq_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_edge_irq_corner_seq)
  function new(string name = "gpio_edge_irq_corner_seq");
    super.new(name);
  endfunction

  task body();
    wr(INTR_RISE_EN, 1);
    wr(INTR_EN, 1);
    for (int unsigned d = 0; d < 6; d++) begin
      pins(0, 6);
      wr(INTR_STATUS, 1);
      fork
        begin
          cfg.ctrl_vif.gin <= 1;
          clk_n(1);
        end
        begin
          clk_n(d);
          wr(INTR_STATUS, 1);
        end
      join
      clk_n(5);
      // cạnh ACCESS ở P + d + 2; cờ đặt ở P + 3: xóa sớm hoặc cùng lúc thì cờ còn
      rd_chk(INTR_STATUS, d <= 1, $sformatf("clear at P+%0d", d + 2));
    end
    pins(0, 6);
    pins(1, 6);
    wr(INTR_EN, 0);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 0, "masked");
    rd_chk(INTR_STATUS, 1, "status kept while masked");
    wr(INTR_EN, 1);
    clk_n(1);
    sb.chk_eq(cfg.ctrl_vif.irq, 1, "level again after enable");
  endtask
endclass
