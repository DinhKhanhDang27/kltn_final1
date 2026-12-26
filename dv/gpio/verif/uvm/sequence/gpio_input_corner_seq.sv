// File: gpio_input_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Độ trễ đồng bộ: chân đổi sau cạnh P thì đọc ở P+2 còn cũ, ở P+3 đã mới.
class gpio_input_corner_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_input_corner_seq)
  function new(string name = "gpio_input_corner_seq");
    super.new(name);
  endfunction

  task body();
    apb_item t;
    for (int unsigned d = 0; d < 3; d++) begin
      pins(0, 6);
      fork
        begin
          cfg.ctrl_vif.gin <= '1;
          clk_n(1);
        end
        begin
          clk_n(d);
          apb_xfer(0, DATA_IN, 0, 0, 0, t);
        end
      join
      // SETUP sau d cạnh, cạnh ACCESS là P + d + 2
      sb.chk_eq(t.rdata, d == 0 ? 0 : im(), $sformatf("DATA_IN sampled at P+%0d", d + 2));
    end
    pins(0, 4);
  endtask
endclass
