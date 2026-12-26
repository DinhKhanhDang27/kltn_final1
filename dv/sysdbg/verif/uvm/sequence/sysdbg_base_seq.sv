// File: sysdbg_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: quét DR, DTMCS, DMI; báo trước cho scoreboard yêu cầu nào phải tới DM.
class sysdbg_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(sysdbg_base_seq)
  sysdbg_env        env_h;
  sysdbg_config     cfg;
  sysdbg_scoreboard sbx;

  function new(string name = "sysdbg_base_seq");
    super.new(name);
  endfunction

  function void bind_env(sysdbg_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;

  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  typedef struct packed {
    bit [6:0]  addr;
    bit [31:0] data;
    bit [1:0]  op;
  } dmi_t;
  dmi_t cap;  // kết quả Capture-DR của lần quét DMI gần nhất
  int unsigned idle_n = 10;  // chu kỳ Run-Test/Idle sau mỗi lần quét

  task scan(bit [4:0] ir, bit [63:0] v, int unsigned len, output bit [63:0] d,
            input int unsigned idle = 2);
    env_h.jtag_h.scan(ir, v, len, idle, d);
    if (ir != 17) env_h.cov_h.hit(ir);
  endtask

  task dtmcs(bit [31:0] v, output bit [63:0] d);
    scan(16, v, 32, d, idle_n);
  endtask

  task dmistat(bit [1:0] exp);
    bit [63:0] d;
    dtmcs(0, d);
    sbx.chk_eq(d[11:10], exp, "dmistat");
  endtask

  task clear_err();
    bit [63:0] d;
    dtmcs(1 << 16, d);
    dmistat(0);
  endtask

  // Lần quét mà DTM phải bỏ qua (đang có lỗi dính hoặc còn giao dịch)
  task dmi_ignored(bit [1:0] op, bit [6:0] addr = 0, bit [31:0] data = 0, int idle = -1);
    bit [63:0] d;
    scan(17, {addr, data, op}, cfg.Abits + 34, d, idle < 0 ? idle_n : idle);
    cap = d[40:0];
    env_h.cov_h.hit(17, op, cap.op);
  endtask

  task dmi(bit [1:0] op, bit [6:0] addr = 0, bit [31:0] data = 0, int idle = -1);
    if (op == 1 || op == 2) sbx.exp_req.push_back({op, addr, data});
    dmi_ignored(op, addr, data, idle);
  endtask

  task dmi_wr(bit [6:0] a, bit [31:0] v);
    dmi(2, a, v);
    sbx.chk_eq(cap.op, 0, "status before write");
  endtask

  task dmi_rd_chk(bit [6:0] a, bit [31:0] v);
    dmi(1, a);
    dmi(0);
    sbx.chk_eq({cap.op, cap.addr, cap.data}, {2'd0, a, v}, $sformatf("DMI read 0x%0h", a));
  endtask
endclass
