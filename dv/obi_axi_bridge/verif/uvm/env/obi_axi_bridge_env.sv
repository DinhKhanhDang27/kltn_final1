// File: obi_axi_bridge_env.sv
// Tác giả: Phạm Chí Đạt
// Env của obi_axi_bridge: agent, scoreboard, coverage.
class obi_axi_bridge_env extends uvm_env;
  `uvm_component_utils(obi_axi_bridge_env)
  obi_axi_bridge_config     cfg;
  obi_axi_bridge_scoreboard sb_h;
  obi_axi_bridge_coverage   cov_h;
  axi_slave_agent           axi_h;
  obi_driver                obi_h;

  function new(string name = "obi_axi_bridge_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(obi_axi_bridge_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("ENV", "no cfg")
    sb_h = obi_axi_bridge_scoreboard::type_id::create("sb_h", this);
    cov_h = obi_axi_bridge_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "axi_h", "vif", cfg.axi_vif);
    axi_h = axi_slave_agent::type_id::create("axi_h", this);
    obi_h = obi_driver::type_id::create("obi_h", this);
    obi_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    axi_h.mon.addr_ap.connect(cov_h.analysis_export);
    axi_h.mon.addr_ap.connect(sb_h.addr_imp);
  endfunction
endclass
