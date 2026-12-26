// File: sysdbg_env.sv
// Tác giả: Phạm Chí Đạt
// Env của sysdbg: agent, scoreboard, coverage.
class sysdbg_env extends uvm_env;
  `uvm_component_utils(sysdbg_env)
  sysdbg_config      cfg;
  sysdbg_scoreboard  sb_h;
  sysdbg_coverage    cov_h;
  sysdbg_jtag_driver jtag_h;
  sysdbg_dm_model    dm_h;
  sysdbg_hart_model  hart_h;
  sysdbg_sba_model   sba_h;

  function new(string name = "sysdbg_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(sysdbg_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = sysdbg_scoreboard::type_id::create("sb_h", this);
    cov_h = sysdbg_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    jtag_h = sysdbg_jtag_driver::type_id::create("jtag_h", this);
    dm_h = sysdbg_dm_model::type_id::create("dm_h", this);
    hart_h = sysdbg_hart_model::type_id::create("hart_h", this);
    sba_h = sysdbg_sba_model::type_id::create("sba_h", this);
    jtag_h.vif = cfg.ctrl_vif;
    dm_h.vif = cfg.ctrl_vif;
    dm_h.sb = sb_h;
    dm_h.passive = (cfg.Mode == 1);
    hart_h.enabled = (cfg.Mode == 1);
    hart_h.vif = cfg.ctrl_vif;
    hart_h.sb = sb_h;
    sba_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    // không có kết nối TLM
  endfunction
endclass
