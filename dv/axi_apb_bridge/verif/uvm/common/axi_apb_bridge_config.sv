// File: axi_apb_bridge_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class axi_apb_bridge_config extends uvm_object;
  `uvm_object_utils(axi_apb_bridge_config)
  virtual axi_apb_bridge_ctrl_if ctrl_vif;
  virtual axi_if axi_vif;
  int unsigned IdWidth;
  function new(string name = "axi_apb_bridge_config");
    super.new(name);
  endfunction
endclass
