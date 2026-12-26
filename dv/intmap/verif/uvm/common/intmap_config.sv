// File: intmap_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class intmap_config extends uvm_object;
  `uvm_object_utils(intmap_config)
  virtual intmap_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  function new(string name = "intmap_config");
    super.new(name);
  endfunction
endclass
