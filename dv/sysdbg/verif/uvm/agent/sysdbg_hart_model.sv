// File: sysdbg_hart_model.sv
// Tác giả: Phạm Chí Đạt
// Hart giả trên cổng slave của Debug Module: báo HALTED, thăm dò cờ GO/RESUME như debug ROM.
class sysdbg_hart_model extends uvm_component;
  `uvm_component_utils(sysdbg_hart_model)
  localparam bit [31:0] Halted = 32'h100, Going = 32'h108, Resuming = 32'h110, Exception = 32'h118, Flags = 32'h400;
  virtual sysdbg_ctrl_if vif;
  dv_scoreboard sb;
  bit busy;  // cổng slave chỉ có một giao dịch mỗi lúc
  bit enabled = 1;
  bit halted;
  bit exc_on_go;
  int unsigned n_go, n_resume;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task access (bit we, bit [31:0] a, bit [31:0] d, output bit [31:0] rd, input bit [3:0] be = 15);
    while (busy) @(posedge vif.clk);
    busy = 1;
    vif.slv_req <= 1;
    vif.slv_we <= we;
    vif.slv_addr <= 32'h1A11_0000 + a;
    vif.slv_be <= be;
    vif.slv_wdata <= d;
    @(posedge vif.clk);
    #1 sb.chk_eq(vif.slv_gnt, 1, "slave port gnt");
    vif.slv_req <= 0;
    @(posedge vif.clk);
    sb.chk_eq(vif.slv_rvalid, 1, "slave port rvalid one cycle after request");
    rd = vif.slv_rdata;
    @(posedge vif.clk);
    sb.chk_eq(vif.slv_rvalid, 0, "slave port rvalid is one cycle");
    busy = 0;
  endtask

  task park_loop();
    bit [31:0] f, x;
    if (vif.ndmreset === 1) halted = 0;
    else if (!halted) begin
      if (vif.debug_req !== 1) return;
      access (1, Halted, 0, x);
      halted = 1;
    end else begin
      access (0, Flags, 0, f);
      if (f[1]) begin
        access (1, Resuming, 0, x);
        halted = 0;
        n_resume++;
      end else if (f[0]) begin
        n_go++;
        access (1, Going, 0, x);
        if (exc_on_go) access (1, Exception, 0, x);
        access (1, Halted, 0, x);
      end
    end
  endtask

  task run_phase(uvm_phase phase);
    forever begin
      repeat (2) @(posedge vif.clk);
      if (enabled && vif.rst_n === 1) park_loop();
    end
  endtask
endclass
