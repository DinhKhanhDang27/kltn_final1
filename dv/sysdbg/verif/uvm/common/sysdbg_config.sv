// File: sysdbg_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class sysdbg_config extends uvm_object;
  `uvm_object_utils(sysdbg_config)
  virtual sysdbg_ctrl_if ctrl_vif;
  int unsigned Abits;
  int unsigned Mode;     // 1: có Debug Module thật
  function new(string name = "sysdbg_config");
    super.new(name);
  endfunction
endclass
