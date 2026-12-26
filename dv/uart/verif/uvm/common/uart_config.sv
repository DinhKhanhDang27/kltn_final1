// File: uart_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class uart_config extends uvm_object;
  `uvm_object_utils(uart_config)
  virtual uart_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  function new(string name = "uart_config");
    super.new(name);
  endfunction
endclass
