// File: dmi_axi_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class dmi_axi_config extends uvm_object;
  `uvm_object_utils(dmi_axi_config)
  virtual dmi_axi_ctrl_if ctrl_vif;
  virtual axi_if axi_vif;
  int unsigned IdWidth;
  function new(string name = "dmi_axi_config");
    super.new(name);
  endfunction
endclass
