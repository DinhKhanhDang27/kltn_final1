// File: prim_arb_rr_config.sv
// Tác giả: Phạm Chí Đạt
// Cấu hình testbench: interface và tham số của DUT, do testbench đặt vào config_db.
class prim_arb_rr_config extends uvm_object;
  `uvm_object_utils(prim_arb_rr_config)
  virtual prim_arb_rr_ctrl_if ctrl_vif;
  int unsigned N;
  function new(string name = "prim_arb_rr_config");
    super.new(name);
  endfunction
endclass
