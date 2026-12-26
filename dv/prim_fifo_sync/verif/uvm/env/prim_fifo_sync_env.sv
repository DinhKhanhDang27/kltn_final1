// File: prim_fifo_sync_env.sv
// Tác giả: Phạm Chí Đạt
// Env của prim_fifo_sync: agent, scoreboard, coverage.
class prim_fifo_sync_env extends uvm_env;
  `uvm_component_utils(prim_fifo_sync_env)
  prim_fifo_sync_config     cfg;
  prim_fifo_sync_scoreboard sb_h;
  prim_fifo_sync_coverage   cov_h;
  prim_fifo_sync_agent      agent_h;

  function new(string name = "prim_fifo_sync_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(prim_fifo_sync_config)::get(this, "", "cfg", cfg))
      `uvm_fatal("ENV", "no cfg")
    sb_h = prim_fifo_sync_scoreboard::type_id::create("sb_h", this);
    cov_h = prim_fifo_sync_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    agent_h = prim_fifo_sync_agent::type_id::create("agent_h", this);
    agent_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    agent_h.mon.ap.connect(sb_h.imp);
    agent_h.mon.ap.connect(cov_h.analysis_export);
  endfunction
endclass
