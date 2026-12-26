// File: sysdbg_dm_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Tác vụ chung khi có Debug Module thật: đọc ghi thanh ghi DM, dừng hart, chờ SBA.
class sysdbg_dm_base_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_dm_base_seq)
  localparam bit [6:0] Data0 = 7'h04, Dmcontrol = 7'h10, Dmstatus = 7'h11, Hartinfo = 7'h12, Abstractcs = 7'h16,
      Command = 7'h17, Progbuf0 = 7'h20, Sbcs = 7'h38, Sbaddr = 7'h39, Sbdata = 7'h3C, Haltsum0 = 7'h40;
  localparam bit [31:0] Haltreq = 1 << 31, Resumereq = 1 << 30, AckReset = 1 << 28, Active = 1;
  localparam bit [31:0] RdOnAddr = 1 << 20, AutoInc = 1 << 16, RdOnData = 1 << 15, ErrClr = 7 << 12, BusyClr = 1 << 22;
  sysdbg_hart_model hart;
  sysdbg_sba_model  sba;
  function new(string name = "sysdbg_dm_base_seq");
    super.new(name);
  endfunction

  task pre_body();
    hart = env_h.hart_h;
    sba  = env_h.sba_h;
  endtask

  task wr(bit [6:0] a, bit [31:0] d);
    dmi(2, a, d);
    sbx.chk_eq(cap.op, 0, "DMI status before write");
  endtask

  task rd(bit [6:0] a, output bit [31:0] d);
    dmi(1, a);
    dmi(0);
    sbx.chk_eq({cap.op, cap.addr}, {2'd0, a}, "DMI read status and address");
    d = cap.data;
  endtask

  task rd_chk(bit [6:0] a, bit [31:0] exp, string what, bit [31:0] mask = '1);
    bit [31:0] d;
    rd(a, d);
    sbx.chk_eq(d & mask, exp & mask, what);
  endtask

  task poll(bit [6:0] a, bit [31:0] mask, bit [31:0] exp, string what);
    bit [31:0] d;
    for (int i = 0; i < 40; i++) begin
      rd(a, d);
      if ((d & mask) == exp) break;
    end
    sbx.chk_eq(d & mask, exp, what);
  endtask

  task activate();
    wr(Dmcontrol, Active);
    clk_n(4);
  endtask

  task halt();
    wr(Dmcontrol, Haltreq | Active);
    poll(Dmstatus, 32'hF00, 32'h300, "all halted");
    wr(Dmcontrol, Active);
  endtask

  function bit [31:0] sbcs(int unsigned size, bit [31:0] flags = 0);
    return (1 << 29) | (size << 17) | flags;
  endfunction

  task sba_idle();
    poll(Sbcs, 1 << 21, 0, "sbbusy clears");
  endtask

  task sba_err(int unsigned code, string what);
    clk_n(30);
    rd_chk(Sbcs, code << 12, what, 7 << 12);
    wr(Sbcs, sbcs(2, ErrClr));
    rd_chk(Sbcs, 0, "sberror cleared", 7 << 12);
  endtask
endclass
