// File: ibex_wrapper_env.sv
// Tác giả: Phạm Chí Đạt
// Env của ibex_wrapper: agent, scoreboard, coverage.
class ibex_wrapper_env extends uvm_env;
  `uvm_component_utils(ibex_wrapper_env)
  ibex_wrapper_config     cfg;
  ibex_wrapper_scoreboard sb_h;
  ibex_wrapper_coverage   cov_h;
  axi_slave_agent         i_h;
  axi_slave_agent         d_h;

  function new(string name = "ibex_wrapper_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(ibex_wrapper_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = ibex_wrapper_scoreboard::type_id::create("sb_h", this);
    cov_h = ibex_wrapper_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "i_h", "vif", cfg.i_vif);
    uvm_config_db#(virtual axi_if)::set(this, "d_h", "vif", cfg.d_vif);
    i_h = axi_slave_agent::type_id::create("i_h", this);
    d_h = axi_slave_agent::type_id::create("d_h", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    i_h.mon.addr_ap.connect(sb_h.addr_imp);
    d_h.mon.addr_ap.connect(sb_h.addr_imp);
    d_h.mon.addr_ap.connect(cov_h.analysis_export);
  endfunction
endclass
