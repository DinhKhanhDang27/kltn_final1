// File: uart_env.sv
// Tác giả: Phạm Chí Đạt
// Env của uart: agent, scoreboard, coverage.
class uart_env extends uvm_env;
  `uvm_component_utils(uart_env)
  uart_config       cfg;
  uart_scoreboard   sb_h;
  uart_coverage     cov_h;
  apb_agent         apb_h;
  uart_serial_agent ser_h;

  function new(string name = "uart_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    if (!uvm_config_db#(uart_config)::get(this, "", "cfg", cfg)) `uvm_fatal("ENV", "no cfg")
    sb_h = uart_scoreboard::type_id::create("sb_h", this);
    cov_h = uart_coverage::type_id::create("cov_h", this);
    sb_h.cfg = cfg;
    cov_h.cfg = cfg;
    uvm_config_db#(virtual apb_if)::set(this, "apb_h", "vif", cfg.apb_vif);
    apb_h = apb_agent::type_id::create("apb_h", this);
    ser_h = uart_serial_agent::type_id::create("ser_h", this);
    ser_h.vif = cfg.ctrl_vif;
  endfunction

  function void connect_phase(uvm_phase phase);
    apb_h.mon.ap.connect(sb_h.apb_imp);
    apb_h.mon.ap.connect(cov_h.analysis_export);
    ser_h.ap.connect(sb_h.frame_imp);
  endfunction
endclass
