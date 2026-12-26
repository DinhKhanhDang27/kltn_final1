// File: axi_xbar_env.sv
// Tác giả: Phạm Chí Đạt
// Env của axi_xbar: agent, scoreboard, coverage.
class axi_xbar_env extends uvm_env;
  `uvm_component_utils(axi_xbar_env)
  axi_xbar_config     cfg;
  axi_xbar_scoreboard sb_h;
  axi_xbar_coverage   cov_h;
  axi_master_agent    mst_h [$];
  axi_slave_agent     slv_h [$];

  function new(string name = "axi_xbar_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(axi_xbar_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = axi_xbar_scoreboard::type_id::create("sb_h", this);
    cov_h = axi_xbar_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    for (int i = 0; i < cfg.M; i++) begin
      virtual axi_if   v;
      axi_master_agent a;
      axi_xbar_tracker trk;
      if (!uvm_config_db#(virtual axi_if)::get(this, "", $sformatf("s%0d", i), v))
        `uvm_fatal("ENV", "no master vif")
      uvm_config_db#(virtual axi_if)::set(this, $sformatf("mst%0d", i), "vif", v);
      a = axi_master_agent::type_id::create($sformatf("mst%0d", i), this);
      mst_h.push_back(a);
      trk = axi_xbar_tracker::type_id::create($sformatf("trk%0d", i), this);
      trk.vif = v;
      trk.cfg = cfg;
      trk.sb = sb_h;
    end
    for (int i = 0; i < cfg.S; i++) begin
      virtual axi_if  v;
      axi_slave_agent a;
      if (!uvm_config_db#(virtual axi_if)::get(this, "", $sformatf("m%0d", i), v))
        `uvm_fatal("ENV", "no slave vif")
      uvm_config_db#(virtual axi_if)::set(this, $sformatf("slv%0d", i), "vif", v);
      a = axi_slave_agent::type_id::create($sformatf("slv%0d", i), this);
      slv_h.push_back(a);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    foreach (mst_h[i]) mst_h[i].mon.addr_ap.connect(cov_h.analysis_export);
    foreach (slv_h[i]) slv_h[i].mon.addr_ap.connect(sb_h.addr_imp);
  endfunction
endclass
