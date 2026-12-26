// File: ibex_wrapper_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class ibex_wrapper_config extends uvm_object;
  `uvm_object_utils(ibex_wrapper_config)
  virtual ibex_wrapper_ctrl_if ctrl_vif;
  virtual axi_if i_vif;
  virtual axi_if d_vif;
  function new(string name = "ibex_wrapper_config");
    super.new(name);
  endfunction
endclass
