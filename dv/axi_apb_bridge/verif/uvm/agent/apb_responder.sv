// File: apb_responder.sv
// Tác giả: Phạm Chí Đạt
// Ngoại vi APB giả: bộ nhớ word, chèn chờ và PSLVERR theo địa chỉ; phát mỗi truy cập đã xong.
class apb_acc extends uvm_object;
  `uvm_object_utils(apb_acc)
  apb_pkg::apb_req_t req;
  function new(string name = "apb_acc");
    super.new(name);
  endfunction
endclass

class apb_responder extends uvm_component;
  `uvm_component_utils(apb_responder)
  virtual axi_apb_bridge_ctrl_if vif;
  uvm_analysis_port #(apb_acc) ap;
  bit [31:0] mem[bit [31:0]];
  bit err[bit [31:0]];
  int unsigned max_wait = 0;
  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  task run_phase(uvm_phase phase);
    apb_acc a;
    int unsigned w;
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1 || !vif.req.psel || vif.req.penable) continue;
      w = rnd_range(0, max_wait);
      vif.rsp <= '0;
      repeat (w) @(posedge vif.clk);
      vif.rsp.pready  <= 1;
      vif.rsp.pslverr <= err.exists(vif.req.paddr);
      vif.rsp.prdata  <= (vif.req.pwrite || err.exists(vif.req.paddr)) ? 0 : mem[vif.req.paddr];
      @(posedge vif.clk);
      a = apb_acc::type_id::create("a");
      a.req = vif.req;
      if (vif.req.pwrite && !err.exists(vif.req.paddr))
        for (int b = 0; b < 4; b++)
        if (vif.req.pstrb[b]) mem[vif.req.paddr][8*b+:8] = vif.req.pwdata[8*b+:8];
      ap.write(a);
      vif.rsp <= '0;
    end
  endtask
endclass
