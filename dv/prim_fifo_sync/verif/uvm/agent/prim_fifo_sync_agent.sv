// File: prim_fifo_sync_agent.sv
// Tác giả: Phạm Chí Đạt
// Driver lái cả hai phía mỗi chu kỳ; monitor phát mẫu ở mọi cạnh clock.
class prim_fifo_sync_driver extends uvm_driver #(prim_fifo_sync_item);
  `uvm_component_utils(prim_fifo_sync_driver)
  virtual prim_fifo_sync_ctrl_if vif;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task run_phase(uvm_phase phase);
    forever begin
      seq_item_port.get_next_item(req);
      vif.wvalid <= req.wvalid;
      vif.wdata  <= req.wdata;
      vif.rready <= req.rready;
      vif.clr    <= req.clr;
      @(posedge vif.clk);
      req.wready = vif.wready;
      req.rvalid = vif.rvalid;
      req.rdata  = vif.rdata;
      req.depth  = vif.depth;
      seq_item_port.item_done();
    end
  endtask
endclass

class prim_fifo_sync_monitor extends uvm_monitor;
  `uvm_component_utils(prim_fifo_sync_monitor)
  virtual prim_fifo_sync_ctrl_if vif;
  uvm_analysis_port #(prim_fifo_sync_item) ap;
  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction
  task run_phase(uvm_phase phase);
    prim_fifo_sync_item t;
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1) continue;
      t = prim_fifo_sync_item::type_id::create("t");
      t.wvalid = vif.wvalid;
      t.wdata = vif.wdata;
      t.rready = vif.rready;
      t.clr = vif.clr;
      t.wready = vif.wready;
      t.rvalid = vif.rvalid;
      t.rdata = vif.rdata;
      t.depth = vif.depth;
      ap.write(t);
    end
  endtask
endclass

class prim_fifo_sync_agent extends uvm_agent;
  `uvm_component_utils(prim_fifo_sync_agent)
  virtual prim_fifo_sync_ctrl_if vif;
  uvm_sequencer #(prim_fifo_sync_item) sqr;
  prim_fifo_sync_driver drv;
  prim_fifo_sync_monitor mon;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  function void build_phase(uvm_phase phase);
    sqr = new("sqr", this);
    drv = prim_fifo_sync_driver::type_id::create("drv", this);
    mon = prim_fifo_sync_monitor::type_id::create("mon", this);
    drv.vif = vif;
    mon.vif = vif;
  endfunction
  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass
