// File: dma_env.sv
// Tác giả: Phạm Chí Đạt
// Env của dma: agent, scoreboard, coverage.
class dma_env extends uvm_env;
  `uvm_component_utils(dma_env)
  dma_config       cfg;
  dma_scoreboard   sb_h;
  dma_coverage     cov_h;
  axi_master_agent axi_h;
  axi_slave_agent  mem_h;
  axis_sink        sink_h;
  apb_agent        apb_h;

  function new(string name = "dma_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(dma_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = dma_scoreboard::type_id::create("sb_h", this);
    cov_h = dma_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual axi_if)::set(this, "axi_h", "vif", cfg.axi_vif);
    uvm_config_db#(virtual axi_if)::set(this, "mem_h", "vif", cfg.mem_vif);
    uvm_config_db#(virtual apb_if)::set(this, "apb_h", "vif", cfg.apb_vif);
    axi_h = axi_master_agent::type_id::create("axi_h", this);
    mem_h = axi_slave_agent::type_id::create("mem_h", this);
    apb_h = apb_agent::type_id::create("apb_h", this);
    sink_h = axis_sink::type_id::create("sink_h", this);
    sink_h.vif = cfg.axis_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    mem_h.mon.addr_ap.connect(sb_h.ar_imp);
    mem_h.mon.addr_ap.connect(cov_h.analysis_export);
  endfunction
endclass
