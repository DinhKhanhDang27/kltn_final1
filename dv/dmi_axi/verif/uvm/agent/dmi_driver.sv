// File: dmi_driver.sv
// Tác giả: Phạm Chí Đạt
// Requester DMI: một yêu cầu một đáp ứng, có thể giữ resp_ready thấp để kiểm đáp ứng ổn định.
class dmi_driver extends uvm_component;
  `uvm_component_utils(dmi_driver)
  virtual dmi_axi_ctrl_if vif;
  int unsigned            resp_delay                            = 0;
  int unsigned            n_ndm;  // số chu kỳ ndmreset cao
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task access (bit [1:0] op, bit [6:0] addr, bit [31:0] data, output bit [31:0] rdata);
    vif.req_valid <= 1;
    vif.req_op <= op;
    vif.req_addr <= addr;
    vif.req_data <= data;
    do @(posedge vif.clk); while (!vif.req_ready);
    vif.req_valid <= 0;
    do @(posedge vif.clk); while (!vif.resp_valid);
    rdata = vif.resp_data;
    repeat (resp_delay) begin
      @(posedge vif.clk);
      if (!vif.resp_valid || vif.resp_data !== rdata)
        `uvm_error("DMI", "response changed before ready")
    end
    if (vif.resp_resp !== 0) `uvm_error("DMI", "resp is not 0")
    vif.resp_ready <= 1;
    @(posedge vif.clk);
    vif.resp_ready <= 0;
    @(posedge vif.clk);
    if (vif.resp_valid) `uvm_error("DMI", "more than one response")
  endtask

  task run_phase(uvm_phase phase);
    forever begin
      @(posedge vif.clk);
      n_ndm += (vif.ndmreset === 1);
    end
  endtask
endclass
