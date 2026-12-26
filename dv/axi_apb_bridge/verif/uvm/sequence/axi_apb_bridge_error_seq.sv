// File: axi_apb_bridge_error_seq.sv
// Tác giả: Phạm Chí Đạt
// PSLVERR của ngoại vi thành SLVERR, dữ liệu 0; giao dịch sau vẫn OKAY.
class axi_apb_bridge_error_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_error_seq)
  function new(string name = "axi_apb_bridge_error_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t;
    env_h.rsp_h.err[32'h100] = 1;
    go(one(1, 32'h100), 2);
    rd_exp(32'h100, 0, 2);
    t = one(1, 32'h104);
    go(t);
    rd_exp(32'h104, t.data[0]);
  endtask
endclass
