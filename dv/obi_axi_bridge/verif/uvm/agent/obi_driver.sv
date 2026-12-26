// File: obi_driver.sv
// Tác giả: Phạm Chí Đạt
// Phía CPU của giao thức OBI: phát yêu cầu, chờ gnt, chờ rvalid; đếm và kiểm thứ tự gnt/rvalid.
class obi_driver extends uvm_component;
  `uvm_component_utils(obi_driver)
  virtual obi_axi_bridge_ctrl_if vif;
  int unsigned n_gnt, n_rvalid;
  bit busy;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task access (bit we, bit [31:0] addr, bit [31:0] wdata, bit [3:0] be, output bit [31:0] rdata,
               output bit err);
    vif.req <= 1;
    vif.we <= we;
    vif.addr <= addr;
    vif.wdata <= wdata;
    vif.be <= be;
    do @(posedge vif.clk); while (!vif.gnt);
    vif.req <= 0;
    do @(posedge vif.clk); while (!vif.rvalid);
    rdata = vif.rdata;
    err   = vif.err;
  endtask

  // Đọc nối sát: giữ req = 1 với địa chỉ kế tiếp trong lúc giao dịch trước chưa xong
  task read_b2b(bit [31:0] base, int unsigned n, output bit [31:0] d[16]);
    fork
      begin
        vif.we <= 0;
        for (int i = 0; i < n; i++) begin
          vif.req  <= 1;
          vif.addr <= base + 4 * i;
          do @(posedge vif.clk); while (!vif.gnt);
        end
        vif.req <= 0;
      end
      for (int i = 0; i < n; i++) begin
        do @(posedge vif.clk); while (!vif.rvalid);
        d[i] = vif.rdata;
      end
    join
  endtask

  task run_phase(uvm_phase phase);
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1) begin
        busy = 0;
        continue;
      end
      if (vif.gnt && !vif.req) `uvm_error("OBI", "gnt without req")
      if (vif.gnt && busy && !vif.rvalid)
        `uvm_error("OBI", "gnt while a transaction is outstanding")
      if (vif.rvalid && !busy) `uvm_error("OBI", "rvalid without outstanding transaction")
      if (vif.err && !vif.rvalid) `uvm_error("OBI", "err without rvalid")
      n_gnt += vif.gnt;
      n_rvalid += vif.rvalid;
      if (vif.rvalid) busy = 0;
      if (vif.gnt) busy = 1;
    end
  endtask
endclass
