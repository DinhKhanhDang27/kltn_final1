// File: sysdbg_dm_model.sv
// Tác giả: Phạm Chí Đạt
// Debug Module giả sau DTM: bộ nhớ theo địa chỉ, trễ, giữ phản hồi, trả lỗi hoặc bận.
class sysdbg_dm_model extends uvm_component;
  `uvm_component_utils(sysdbg_dm_model)
  virtual sysdbg_ctrl_if vif;
  sysdbg_scoreboard sb;
  bit [31:0] mem[128];
  bit [1:0] resp_of[128];  // 2 lỗi, 3 bận
  int unsigned latency = 1;
  bit passive;  // có Debug Module thật
  bit hold;  // không trả phản hồi
  int unsigned n_rst;  // số chu kỳ dmi_rst_no thấp
  int wait_cnt = -1;  // -1: không có yêu cầu đang chờ
  bit [1:0] op;
  bit [6:0] addr;
  function new(string name, uvm_component parent);
    super.new(name, parent);
    foreach (mem[a]) mem[a] = 32'hC0DE_0000 ^ (a * 32'h0101_0101);
  endfunction

  function void respond();
    vif.resp_valid <= 1;
    vif.resp_resp  <= resp_of[addr];
    vif.resp_data  <= (resp_of[addr] == 0 && op == 1) ? mem[addr] : 0;
    wait_cnt = -1;
  endfunction

  function void idle();
    wait_cnt = -1;
    vif.resp_valid <= 0;
    vif.req_ready  <= 1;
  endfunction

  // Có Debug Module thật: chỉ chép yêu cầu cho scoreboard (dm_top luôn nhận trong chu kỳ valid đầu khi rảnh)
  task run_phase(uvm_phase phase);
    forever begin
      @(posedge vif.clk);
      if (passive) begin
        if (vif.rst_n === 1 && vif.req_valid === 1 && vif.req_ready === 1)
          sb.write_req(vif.req_op, vif.req_addr, vif.req_data);
        continue;
      end
      if (vif.rst_n !== 1 || vif.dmi_rst_n !== 1) begin
        n_rst += (vif.rst_n === 1);
        idle();
      end else if (vif.resp_valid && vif.resp_ready) idle();
      else if (vif.req_valid && vif.req_ready) begin
        op   = vif.req_op;
        addr = vif.req_addr;
        sb.write_req(op, addr, vif.req_data);
        if (op == 2 && resp_of[addr] == 0) mem[addr] = vif.req_data;
        vif.req_ready <= 0;
        wait_cnt = latency;
      end
      if (wait_cnt > 0) wait_cnt--;
      if (wait_cnt == 0 && !hold) respond();
    end
  endtask
endclass
