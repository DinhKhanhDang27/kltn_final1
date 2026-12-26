// File: prim_arb_rr_agent.sv
// Tác giả: Phạm Chí Đạt
// Driver lái một item mỗi chu kỳ; monitor phát mẫu ở mọi cạnh clock.
class prim_arb_rr_driver extends uvm_driver #(prim_arb_rr_item);
  `uvm_component_utils(prim_arb_rr_driver)
  virtual prim_arb_rr_ctrl_if vif;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task run_phase(uvm_phase phase);
    forever begin
      seq_item_port.get_next_item(req);
      vif.req  <= req.req;
      vif.lock <= req.lock;
      vif.ack  <= req.ack;
      @(posedge vif.clk);
      req.gnt = vif.gnt;
      req.idx = vif.idx;
      req.vld = vif.vld;
      seq_item_port.item_done();
    end
  endtask
endclass

class prim_arb_rr_monitor extends uvm_monitor;
  `uvm_component_utils(prim_arb_rr_monitor)
  virtual prim_arb_rr_ctrl_if vif;
  uvm_analysis_port #(prim_arb_rr_item) ap;
  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction
  task run_phase(uvm_phase phase);
    prim_arb_rr_item t;
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1) continue;
      t = prim_arb_rr_item::type_id::create("t");
      t.req = vif.req;
      t.lock = vif.lock;
      t.ack = vif.ack;
      t.gnt = vif.gnt;
      t.idx = vif.idx;
      t.vld = vif.vld;
      ap.write(t);
    end
  endtask
endclass

class prim_arb_rr_agent extends uvm_agent;
  `uvm_component_utils(prim_arb_rr_agent)
  virtual prim_arb_rr_ctrl_if vif;
  uvm_sequencer #(prim_arb_rr_item) sqr;
  prim_arb_rr_driver drv;
  prim_arb_rr_monitor mon;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  function void build_phase(uvm_phase phase);
    sqr = new("sqr", this);
    drv = prim_arb_rr_driver::type_id::create("drv", this);
    mon = prim_arb_rr_monitor::type_id::create("mon", this);
    drv.vif = vif;
    mon.vif = vif;
  endfunction
  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass
