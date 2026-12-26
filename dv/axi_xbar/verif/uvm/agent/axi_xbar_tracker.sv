// File: axi_xbar_tracker.sv
// Tác giả: Phạm Chí Đạt
// Theo dõi một master: các giao dịch cùng hướng đang bay chỉ tới một slave và không quá MaxOutstanding.
class axi_xbar_tracker extends uvm_component;
  `uvm_component_utils(axi_xbar_tracker)
  virtual axi_if  vif;
  axi_xbar_config cfg;
  dv_scoreboard   sb;
  int             cnt   [2];  // [hướng], 1 là ghi
  int             target[2];

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void track(int w, bit ax, bit [31:0] addr, bit [7:0] len, bit fin);
    int slv = cfg.route(addr, len);
    if (ax) begin
      if (cnt[w] > 0) sb.chk(target[w] == slv, "one target while transactions are outstanding");
      target[w] = slv;
      cnt[w] = cnt[w] + 1;
      sb.chk(cnt[w] <= cfg.MaxOut, $sformatf("%0d transactions outstanding", cnt[w]));
    end
    if (fin) cnt[w] = cnt[w] - 1;
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1) begin
        cnt[0] = 0;
        cnt[1] = 0;
      end else begin
        track(1, vif.awvalid && vif.awready, vif.awaddr, vif.awlen, vif.bvalid && vif.bready);
        track(0, vif.arvalid && vif.arready, vif.araddr, vif.arlen,
              vif.rvalid && vif.rready && vif.rlast);
      end
    end
  endtask
endclass
