// File: axi_xbar_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class axi_xbar_config extends uvm_object;
  `uvm_object_utils(axi_xbar_config)
  virtual axi_xbar_ctrl_if ctrl_vif;
  int unsigned M, S, IdWidth, MaxOut;
  bit BurstEn;

  // Slave đích; S là slave lỗi nội bộ
  function int route(bit [31:0] addr, bit [7:0] len);
    if (addr[31:24] >= S || (len != 0 && !BurstEn)) return S;
    return addr[31:24];
  endfunction
  function new(string name = "axi_xbar_config");
    super.new(name);
  endfunction
endclass
