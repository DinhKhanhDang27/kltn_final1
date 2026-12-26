// File: sha256_env.sv
// Tác giả: Phạm Chí Đạt
// Env của sha256: agent, scoreboard, coverage.
class sha256_env extends uvm_env;
  `uvm_component_utils(sha256_env)
  sha256_config      cfg;
  sha256_scoreboard  sb_h;
  sha256_coverage    cov_h;
  axis_sequencer     sqr;
  axis_source_driver drv;

  function new(string name = "sha256_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(sha256_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = sha256_scoreboard::type_id::create("sb_h", this);
    cov_h = sha256_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    sqr = axis_sequencer::type_id::create("sqr", this);
    drv = axis_source_driver::type_id::create("drv", this);
    drv.vif = cfg.axis_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass
