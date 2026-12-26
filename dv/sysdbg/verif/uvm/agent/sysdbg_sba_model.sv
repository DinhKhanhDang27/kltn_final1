// File: sysdbg_sba_model.sv
// Tác giả: Phạm Chí Đạt
// Bộ nhớ ở cổng SBA master: trễ gnt và rvalid đặt được, vùng 0x3000_0xxx trả lỗi, có thể giữ gnt.
class sysdbg_sba_model extends uvm_component;
  `uvm_component_utils(sysdbg_sba_model)
  virtual sysdbg_ctrl_if vif;
  byte unsigned mem[4096];
  int unsigned gnt_delay, rsp_delay, n_acc;
  bit stall;
  bit [68:0] last;  // {we, addr, be, wdata}
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function bit [31:0] word(bit [31:0] a);
    for (int i = 0; i < 4; i++) word[8*i+:8] = mem[{a[11:2], 2'(i)}];
  endfunction

  function void put(bit [31:0] a, bit [31:0] d);
    for (int i = 0; i < 4; i++) mem[{a[11:2], 2'(i)}] = d[8*i+:8];
  endfunction

  task run_phase(uvm_phase phase);
    bit bad;
    bit [31:0] a;
    forever begin
      do @(posedge vif.clk); while (vif.rst_n !== 1 || vif.sba_req !== 1 || stall);
      repeat (gnt_delay) @(posedge vif.clk);
      vif.sba_gnt <= 1;
      @(posedge vif.clk);
      a = vif.sba_addr;
      last = {vif.sba_we, vif.sba_addr, vif.sba_be, vif.sba_wdata};
      n_acc++;
      bad = a[31:12] == 20'h30000;
      if (vif.sba_we && !bad)
        for (int i = 0; i < 4; i++)
        if (vif.sba_be[i]) mem[{a[11:2], 2'(i)}] = vif.sba_wdata[8*i+:8];
      vif.sba_gnt <= 0;
      repeat (rsp_delay) @(posedge vif.clk);
      vif.sba_rvalid <= 1;
      vif.sba_err <= bad;
      vif.sba_rdata <= word(a);
      @(posedge vif.clk);
      vif.sba_rvalid <= 0;
      vif.sba_err <= 0;
    end
  endtask
endclass
