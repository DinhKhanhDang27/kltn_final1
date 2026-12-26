// File: obi_axi_bridge_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class obi_axi_bridge_config extends uvm_object;
  `uvm_object_utils(obi_axi_bridge_config)
  virtual obi_axi_bridge_ctrl_if ctrl_vif;
  virtual axi_if axi_vif;
  int unsigned IdWidth;
  bit [11:0] AxiId;
  bit [2:0] AxProt;
  function new(string name = "obi_axi_bridge_config");
    super.new(name);
  endfunction
endclass
