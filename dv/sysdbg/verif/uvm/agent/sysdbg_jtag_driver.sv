// File: sysdbg_jtag_driver.sv
// Tác giả: Phạm Chí Đạt
// Bộ quét JTAG: capture, dịch LSB trước, update; tín hiệu điều khiển đổi ở cạnh xuống TCK.
class sysdbg_jtag_driver extends uvm_component;
  `uvm_component_utils(sysdbg_jtag_driver)
  virtual sysdbg_ctrl_if vif;
  event updated;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task scan(bit [4:0] ir, bit [63:0] value, int unsigned len, int unsigned idle,
            output bit [63:0] out);
    out = 0;
    @(negedge vif.tck);
    vif.ir = ir;
    vif.capture = 1;
    @(negedge vif.tck);
    vif.capture = 0;
    vif.shift   = 1;
    for (int unsigned i = 0; i < len; i++) begin
      #1 out[i] = vif.tdo;
      vif.tdi = value[i];
      @(negedge vif.tck);
    end
    vif.shift = 0;
    vif.tdi = 0;
    vif.update = 1;
    @(posedge vif.tck);
    ->updated;
    @(negedge vif.tck);
    vif.update = 0;
    repeat (idle) @(negedge vif.tck);
  endtask
endclass
