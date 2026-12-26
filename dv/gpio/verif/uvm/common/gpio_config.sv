// File: gpio_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class gpio_config extends uvm_object;
  `uvm_object_utils(gpio_config)
  virtual gpio_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  int unsigned NumOut;
  int unsigned NumIn;
  function new(string name = "gpio_config");
    super.new(name);
  endfunction
endclass
