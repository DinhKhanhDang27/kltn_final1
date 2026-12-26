// File: sha256_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class sha256_config extends uvm_object;
  `uvm_object_utils(sha256_config)
  virtual sha256_ctrl_if ctrl_vif;
  virtual axis_if axis_vif;
  bit DoubleBuf;
  function new(string name = "sha256_config");
    super.new(name);
  endfunction
endclass
