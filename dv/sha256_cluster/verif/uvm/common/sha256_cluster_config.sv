// File: sha256_cluster_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class sha256_cluster_config extends uvm_object;
  `uvm_object_utils(sha256_cluster_config)
  virtual sha256_cluster_ctrl_if ctrl_vif;
  virtual apb_if apb_vif;
  virtual axis_if axis_vif;
  int unsigned NumCores;
  int unsigned InFifoDepth;
  int unsigned ResFifoDepth;
  int unsigned CpuFifoDepth;
  function new(string name = "sha256_cluster_config");
    super.new(name);
  endfunction
endclass
