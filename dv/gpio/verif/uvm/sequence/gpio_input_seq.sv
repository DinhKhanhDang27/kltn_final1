// File: gpio_input_seq.sv
// Tác giả: Phạm Chí Đạt
// DATA_IN theo chân vào sau đồng bộ, từng chân và mẫu.
class gpio_input_seq extends gpio_base_seq;
  `uvm_object_utils(gpio_input_seq)
  function new(string name = "gpio_input_seq");
    super.new(name);
  endfunction

  task body();
    for (int i = 0; i < cfg.NumIn; i++) begin
      pins(32'd1 << i, 4);
      rd_chk(DATA_IN, 32'd1 << i, "one input high");
    end
    pins(32'hA5C3_0F96, 4);
    rd_chk(DATA_IN, 32'hA5C3_0F96 & im(), "input pattern");
    pins(0, 4);
  endtask
endclass
