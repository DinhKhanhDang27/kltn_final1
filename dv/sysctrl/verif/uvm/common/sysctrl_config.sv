// File: sysctrl_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class sysctrl_config extends uvm_object;
  `uvm_object_utils(sysctrl_config)
  virtual sysctrl_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  int unsigned ResetCycles;
  int unsigned SocTarget;
  function new(string name = "sysctrl_config");
    super.new(name);
  endfunction
endclass
