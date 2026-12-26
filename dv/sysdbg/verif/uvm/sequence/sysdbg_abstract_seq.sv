// File: sysdbg_abstract_seq.sv
// Tác giả: Phạm Chí Đạt
// data0/1, progbuf hiện ở cổng slave; lệnh Access Register chạy qua GO, GOING, HALTED.
class sysdbg_abstract_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_abstract_seq)
  function new(string name = "sysdbg_abstract_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    activate();
    halt();
    wr(Data0, 32'h1122_3344);
    wr(Data0 + 1, 32'h5566_7788);
    wr(Progbuf0, 32'h0010_0073);
    hart.access(0, 32'h380, 0, d);
    sbx.chk_eq(d, 32'h1122_3344, "data0 at slave port");
    hart.access(0, 32'h384, 0, d);
    sbx.chk_eq(d, 32'h5566_7788, "data1 at slave port");
    hart.access(0, 32'h360, 0, d);
    sbx.chk_eq(d, 32'h0010_0073, "progbuf0 at slave port");
    hart.access(1, 32'h380, 32'hCAFE_BABE, d);
    rd_chk(Data0, 32'hCAFE_BABE, "data0 written by hart");
    hart.access(1, 32'h380, 32'h0000_00EE, d, 1);
    rd_chk(Data0, 32'hCAFE_BAEE, "byte enable");
    wr(Command, 32'h0022_1001);
    poll(Abstractcs, 1 << 12, 0, "command finished");
    rd_chk(Abstractcs, 32'h0800_0002, "abstractcs: no error, 8 progbuf, 2 data", 32'h1F00_170F);
    sbx.chk_eq(hart.n_go, 1, "hart executed once");
  endtask
endclass
