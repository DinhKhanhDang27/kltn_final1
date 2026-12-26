// File: timer_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class timer_config extends uvm_object;
  `uvm_object_utils(timer_config)
  virtual timer_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  function new(string name = "timer_config");
    super.new(name);
  endfunction
endclass
