// File: dmi_axi_env.sv
// Tác giả: Phạm Chí Đạt
// Env của dmi_axi: agent, scoreboard, coverage.
class dmi_axi_env extends uvm_env;
  `uvm_component_utils(dmi_axi_env)
  dmi_axi_config     cfg;
  dmi_axi_scoreboard sb_h;
  dmi_axi_coverage   cov_h;
  axi_slave_agent    axi_h;
  dmi_driver         dmi_h;

  function new(string name = "dmi_axi_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(dmi_axi_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = dmi_axi_scoreboard::type_id::create("sb_h", this);
    cov_h = dmi_axi_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "axi_h", "vif", cfg.axi_vif);
    axi_h = axi_slave_agent::type_id::create("axi_h", this);
    dmi_h = dmi_driver::type_id::create("dmi_h", this);
    dmi_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    axi_h.mon.addr_ap.connect(cov_h.analysis_export);
    axi_h.mon.addr_ap.connect(sb_h.addr_imp);
  endfunction
endclass
