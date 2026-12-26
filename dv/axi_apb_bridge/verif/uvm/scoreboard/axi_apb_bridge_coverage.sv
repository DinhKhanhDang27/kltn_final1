// File: axi_apb_bridge_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng của yêu cầu AXI: hướng, độ dài burst, kích thước, kiểu burst.
class axi_apb_bridge_coverage extends uvm_subscriber #(axi_item);
  `uvm_component_utils(axi_apb_bridge_coverage)
  axi_apb_bridge_config cfg;
  axi_item t;
  covergroup cg;
    cp_dir: coverpoint t.write;
    cp_len: coverpoint t.len {
      bins one = {0}; bins short_b = {[1 : 15]}; bins long_b = {[16 : 254]}; bins max = {255};
    }
    cp_burst: coverpoint t.burst {bins b[] = {0, 1, 2};}
    x_dir_len: cross cp_dir, cp_len;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void write(axi_item t);
    this.t = t;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
