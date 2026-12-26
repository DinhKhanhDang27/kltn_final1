// File: sha256_cluster_coverage.sv
// Tác giả: Phạm Chí Đạt
// Độ phủ chức năng: mọi thanh ghi, đọc/ghi, có và không có PSLVERR.
class sha256_cluster_coverage extends uvm_subscriber #(apb_item);
  `uvm_component_utils(sha256_cluster_coverage)
  sha256_cluster_config cfg;
  apb_item t;
  covergroup cg;
    cp_reg: coverpoint t.addr[11:2] {
      bins r[] = {0, 1, 2, 3, 4, 5, 6, 8, 9, 16, 17, 18, 19, 32, 33, 34, 35, 36, 64, 65, 66, 67, 72, 73, 74, 75, 76, 77, 78, 79};
    }
    cp_dir: coverpoint t.write;
    cp_err: coverpoint t.slverr;
    x_reg_dir: cross cp_reg, cp_dir;
  endgroup
  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction
  function void write(apb_item t);
    this.t = t;
    cg.sample();
  endfunction
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage %0.1f%%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
