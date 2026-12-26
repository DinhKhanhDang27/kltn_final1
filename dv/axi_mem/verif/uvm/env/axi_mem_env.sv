// File: axi_mem_env.sv
// Tác giả: Phạm Chí Đạt
// Env của axi_mem: agent, scoreboard, coverage.
class axi_mem_env extends uvm_env;
  `uvm_component_utils(axi_mem_env)
  axi_mem_config     cfg;
  axi_mem_scoreboard sb_h;
  axi_mem_coverage   cov_h;
  axi_master_agent   axi_h;

  function new(string name = "axi_mem_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(axi_mem_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = axi_mem_scoreboard::type_id::create("sb_h", this);
    cov_h = axi_mem_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "axi_h", "vif", cfg.axi_vif);
    axi_h = axi_master_agent::type_id::create("axi_h", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    axi_h.mon.addr_ap.connect(cov_h.analysis_export);
  endfunction
endclass
