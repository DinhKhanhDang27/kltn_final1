// File: prim_arb_rr_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng: số bên yêu cầu, khóa, ack, có cấp quyền.
class prim_arb_rr_coverage extends uvm_subscriber #(prim_arb_rr_item);
  `uvm_component_utils(prim_arb_rr_coverage)
  prim_arb_rr_config cfg;
  prim_arb_rr_item   t;
  covergroup cg;
    cp_req: coverpoint $countones(t.req) {bins none = {0}; bins one = {1}; bins many = {[2 : 64]};}
    cp_lock: coverpoint t.lock;
    cp_ack: coverpoint t.ack;
    cp_vld: coverpoint t.vld;
    x_lock_vld: cross cp_lock, cp_vld;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void write(prim_arb_rr_item t);
    this.t = t;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
