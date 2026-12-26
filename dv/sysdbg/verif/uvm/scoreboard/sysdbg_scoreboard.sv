// File: sysdbg_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình DTM: yêu cầu DMI tới DM phải đúng thứ tự và nội dung các lần quét được chấp nhận.
class sysdbg_scoreboard extends dv_scoreboard;
  `uvm_component_utils(sysdbg_scoreboard)
  sysdbg_config cfg;
  bit [40:0] exp_req[$];  // {op, addr[6:0], data}
  int unsigned n_req;

  function new(string name, uvm_component parent);
    super.new(name, parent);

  endfunction

  function void write_req(bit [1:0] op, bit [6:0] addr, bit [31:0] data);
    bit [40:0] e;
    n_req++;
    if (exp_req.size() == 0)
      chk(0, $sformatf("unexpected DMI request op %0d addr 0x%0h", op, addr));
    else begin
      e = exp_req.pop_front();
      chk_eq({op, addr}, e[40:32], "DMI request op, address");
      if (op == 2) chk_eq(data, e[31:0], "DMI write data");
    end
  endfunction
endclass
