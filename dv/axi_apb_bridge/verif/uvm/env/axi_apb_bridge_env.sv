// File: axi_apb_bridge_env.sv
// Tác giả: Phạm Chí Đạt
// Env của axi_apb_bridge: agent, scoreboard, coverage.
class axi_apb_bridge_env extends uvm_env;
  `uvm_component_utils(axi_apb_bridge_env)
  axi_apb_bridge_config     cfg;
  axi_apb_bridge_scoreboard sb_h;
  axi_apb_bridge_coverage   cov_h;
  axi_master_agent          axi_h;
  apb_responder             rsp_h;

  function new(string name = "axi_apb_bridge_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(axi_apb_bridge_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("ENV", "no cfg")
    sb_h = axi_apb_bridge_scoreboard::type_id::create("sb_h", this);
    cov_h = axi_apb_bridge_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "axi_h", "vif", cfg.axi_vif);
    axi_h = axi_master_agent::type_id::create("axi_h", this);
    rsp_h = apb_responder::type_id::create("rsp_h", this);
    rsp_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    axi_h.mon.addr_ap.connect(cov_h.analysis_export);
    rsp_h.ap.connect(sb_h.apb_imp);
  endfunction
endclass
