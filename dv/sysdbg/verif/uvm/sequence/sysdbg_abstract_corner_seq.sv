// File: sysdbg_abstract_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// cmderr 4 khi hart đang chạy, 2 khi lệnh không hỗ trợ, 3 khi có ngoại lệ; xóa bằng ghi 1.
class sysdbg_abstract_corner_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_abstract_corner_seq)
  function new(string name = "sysdbg_abstract_corner_seq");
    super.new(name);
  endfunction

  task cmderr(int unsigned code, string what);
    rd_chk(Abstractcs, code << 8, what, 7 << 8);
    wr(Abstractcs, 7 << 8);
    rd_chk(Abstractcs, 0, "cmderr cleared", 7 << 8);
  endtask

  task body();
    activate();
    wr(Command, 32'h0022_1001);
    cmderr(4, "hart running");
    halt();
    wr(Command, 32'h0100_0000);
    cmderr(2, "quick access not supported");
    hart.exc_on_go = 1;
    wr(Command, 32'h0022_1002);
    poll(Abstractcs, 1 << 12, 0, "command finished");
    cmderr(3, "exception");
    hart.exc_on_go = 0;
    wr(Command, 32'h0022_1003);
    poll(Abstractcs, 32'h1700, 0, "next command works");
  endtask
endclass
