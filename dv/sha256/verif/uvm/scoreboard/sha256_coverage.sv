// File: sha256_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng của message: số byte của beat cuối, chế độ khởi tạo, RAW, số block.
class sha256_coverage extends uvm_component;
  `uvm_component_utils(sha256_coverage)
  sha256_config cfg;
  int unsigned n;
  bit [1:0] init;
  bit raw;
  covergroup cg;
    cp_mod: coverpoint n % 4;
    cp_edge: coverpoint n % 64 {
      bins low = {[0 : 54]}; bins last_fit = {55}; bins spill = {[56 : 63]};
    }
    cp_init: coverpoint init {bins iv = {1}; bins load = {2};}
    cp_raw: coverpoint raw;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void hit(int unsigned bytes, bit [1:0] i, bit r);
    n = bytes;
    init = i;
    raw = r;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
