// File: dma_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class dma_config extends uvm_object;
  `uvm_object_utils(dma_config)
  virtual dma_ctrl_if ctrl_vif;
  virtual axi_if axi_vif;     // cổng thanh ghi
  virtual axi_if mem_vif;     // cổng đọc bộ nhớ
  virtual axis_if axis_vif;
  virtual apb_if apb_vif;     // thanh ghi sha256_cluster (cấu hình tích hợp)
  int unsigned MaxBurst;
  int unsigned IdWidth;
  int unsigned NumCores;
  function new(string name = "dma_config");
    super.new(name);
  endfunction
endclass
