// File: prim_fifo_sync_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class prim_fifo_sync_config extends uvm_object;
  `uvm_object_utils(prim_fifo_sync_config)
  virtual prim_fifo_sync_ctrl_if ctrl_vif;
  int unsigned Width;
  int unsigned Depth;
  function new(string name = "prim_fifo_sync_config");
    super.new(name);
  endfunction
endclass
