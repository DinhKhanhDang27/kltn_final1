// File: sysctrl_env.sv
// Tác giả: Phạm Chí Đạt
// Env của sysctrl: agent, scoreboard, coverage.
class sysctrl_env extends uvm_env;
  `uvm_component_utils(sysctrl_env)
  sysctrl_config     cfg;
  sysctrl_scoreboard sb_h;
  sysctrl_coverage   cov_h;
  apb_agent          apb_h;

  function new(string name = "sysctrl_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(sysctrl_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = sysctrl_scoreboard::type_id::create("sb_h", this);
    cov_h = sysctrl_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual apb_if)::set(this, "apb_h", "vif", cfg.apb_vif);
    apb_h = apb_agent::type_id::create("apb_h", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    apb_h.mon.ap.connect(sb_h.apb_imp);
    apb_h.mon.ap.connect(cov_h.analysis_export);
  endfunction
endclass
