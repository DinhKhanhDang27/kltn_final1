// File: intmap_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình tổ hợp: irq_fast = irq & ENABLE, irq_software = SW_IRQ, so ở mọi chu kỳ.
class intmap_scoreboard extends dv_scoreboard;
  `uvm_component_utils(intmap_scoreboard)
  uvm_analysis_imp #(apb_item, intmap_scoreboard)        apb_imp;
  intmap_config                                          cfg;
  bit                                             [14:0] enable;
  bit                                                    sw;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void write(apb_item t);
    if (t.slverr) return;
    if (t.write) begin
      if (t.addr == ENABLE) enable = t.wdata[14:0];
      if (t.addr == SW_IRQ) sw = t.wdata[0];
    end else begin
      if (t.addr == RAW) chk_eq(t.rdata, cfg.ctrl_vif.irq, "RAW follows irq_i");
      if (t.addr == STATUS) chk_eq(t.rdata, cfg.ctrl_vif.irq & enable, "STATUS = RAW & ENABLE");
    end
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(negedge cfg.ctrl_vif.clk);
      if (cfg.ctrl_vif.rst_n !== 1) begin
        enable = 0;
        sw = 0;
      end
      chk_eq(cfg.ctrl_vif.irq_fast, cfg.ctrl_vif.irq & enable, "irq_fast_o");
      chk_eq(cfg.ctrl_vif.irq_software, sw, "irq_software_o");
    end
  endtask
endclass
