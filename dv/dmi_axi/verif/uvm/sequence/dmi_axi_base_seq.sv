// File: dmi_axi_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung: đọc/ghi thanh ghi DM qua DMI, bật dmactive, chờ sbbusy.
class dmi_axi_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(dmi_axi_base_seq)
  dmi_axi_env        env_h;
  dmi_axi_config     cfg;
  dmi_axi_scoreboard sbx;

  function new(string name = "dmi_axi_base_seq");
    super.new(name);
  endfunction

  function void bind_env(dmi_axi_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;
    dmi   = e.dmi_h;
    mem   = e.axi_h.drv;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  localparam bit [6:0] Dmcontrol = 7'h10, Dmstatus = 7'h11, Sbcs = 7'h38, Sbaddr = 7'h39, Sbdata = 7'h3C;
  localparam bit [31:0] SbcsRst = 32'h2004_0404;
  localparam bit [31:0] RdOnAddr = 1 << 20, AutoInc = 1 << 16, RdOnData = 1 << 15, Acc32 = 2 << 17;
  dmi_driver dmi;
  axi_slave_driver mem;

  task wr(bit [6:0] a, bit [31:0] d);
    bit [31:0] r;
    dmi.access(2, a, d, r);
  endtask

  task rd(bit [6:0] a, output bit [31:0] d);
    dmi.access(1, a, 0, d);
  endtask

  task rd_chk(bit [6:0] a, bit [31:0] exp, string what, bit [31:0] mask = '1);
    bit [31:0] d;
    rd(a, d);
    sbx.chk_eq(d & mask, exp & mask, what);
  endtask

  task idle();
    bit [31:0] d;
    repeat (200) begin
      rd(Sbcs, d);
      if (!d[21]) return;
    end
    sbx.chk(0, "sbbusy stuck");
  endtask

  // sberror ở [14:12], sbbusyerror ở bit 22
  task err_chk(bit [2:0] e, bit be, string what);
    idle();
    rd_chk(Sbcs, (32'(be) << 22) | (32'(e) << 12), what, 32'h0040_7000);
  endtask

  task bus_chk(int unsigned n, string what);
    clk_n(4);
    sbx.chk_eq(sbx.n_bus, n, what);
  endtask
endclass
