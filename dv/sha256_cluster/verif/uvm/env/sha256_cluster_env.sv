// File: sha256_cluster_env.sv
// Tác giả: Phạm Chí Đạt
// Env của sha256_cluster: agent, scoreboard, coverage.
class sha256_cluster_env extends uvm_env;
  `uvm_component_utils(sha256_cluster_env)
  sha256_cluster_config     cfg;
  sha256_cluster_scoreboard sb_h;
  sha256_cluster_coverage   cov_h;
  apb_agent                 apb_h;
  axis_sequencer            axis_sqr;
  axis_source_driver        axis_h;

  function new(string name = "sha256_cluster_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(sha256_cluster_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("ENV", "no cfg")
    sb_h = sha256_cluster_scoreboard::type_id::create("sb_h", this);
    cov_h = sha256_cluster_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual apb_if)::set(this, "apb_h", "vif", cfg.apb_vif);
    apb_h = apb_agent::type_id::create("apb_h", this);
    axis_sqr = axis_sequencer::type_id::create("axis_sqr", this);
    axis_h = axis_source_driver::type_id::create("axis_h", this);
    axis_h.vif = cfg.axis_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    apb_h.mon.ap.connect(sb_h.apb_imp);
    apb_h.mon.ap.connect(cov_h.analysis_export);
    axis_h.seq_item_port.connect(axis_sqr.seq_item_export);
  endfunction
endclass
