// File: sysdbg_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng: lệnh DMI, thanh ghi IR và trạng thái trả về.
class sysdbg_coverage extends uvm_component;
  `uvm_component_utils(sysdbg_coverage)
  sysdbg_config cfg;
  bit [4:0] ir;
  bit [1:0] op;
  bit [1:0] st;
  covergroup cg;
    cp_ir: coverpoint ir {
      bins idcode = {1}; bins dtmcs = {16}; bins dmi = {17}; bins bypass = {0, [2 : 15], [18 : 31]};
    }
    cp_op: coverpoint op iff (ir == 17);
    cp_st: coverpoint st iff (ir == 17) {bins ok = {0}; bins failed = {2}; bins busy = {3};}
    x_op_st: cross cp_op, cp_st;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void hit(bit [4:0] ir, bit [1:0] op = 0, bit [1:0] st = 0);
    this.ir = ir;
    this.op = op;
    this.st = st;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
