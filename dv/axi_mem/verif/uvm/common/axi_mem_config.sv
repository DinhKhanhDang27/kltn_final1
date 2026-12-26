// File: axi_mem_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class axi_mem_config extends uvm_object;
  `uvm_object_utils(axi_mem_config)
  virtual axi_mem_ctrl_if ctrl_vif;
  virtual axi_if axi_vif;
  int unsigned DepthWords;
  int unsigned IdWidth;
  bit ReadOnly;
  bit HasInit;
  function new(string name = "axi_mem_config");
    super.new(name);
  endfunction
endclass
