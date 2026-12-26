// File: sysdbg_sba_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// sberror 2, 3, 4 chặn truy cập tới khi xóa; ghi khi đang bận đặt sbbusyerror.
class sysdbg_sba_error_corner_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_sba_error_corner_seq)
  function new(string name = "sysdbg_sba_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    activate();
    wr(Sbcs, sbcs(2));
    wr(Sbaddr, 32'h3000_0010);
    wr(Sbdata, 1);
    clk_n(30);
    n = sba.n_acc;
    wr(Sbaddr, 32'h2000_0300);
    wr(Sbdata, 32'hAAAA_5555);
    clk_n(30);
    sbx.chk_eq(sba.n_acc, n, "blocked while sberror is set");
    sba_err(2, "bus error");
    wr(Sbaddr, 32'h2000_0302);
    wr(Sbdata, 1);
    sba_err(3, "misaligned");
    wr(Sbcs, sbcs(3));
    wr(Sbaddr, 32'h2000_0400);
    wr(Sbdata, 1);
    sba_err(4, "unsupported size");
    sba.stall = 1;
    wr(Sbaddr, 32'h2000_0500);
    wr(Sbdata, 32'h77);
    rd_chk(Sbcs, 1 << 21, "busy, no error yet", 3 << 21);
    dmi(2, Sbdata, 32'h88);
    dmi(0);
    sbx.chk_eq(cap.op, 3, "DMI reports busy");
    clear_err();
    sba.stall = 0;
    sba_idle();
    rd_chk(Sbcs, BusyClr, "sbbusyerror", BusyClr);
    sbx.chk_eq(sba.word(32'h500), 32'h77, "first write done, second dropped");
    wr(Sbcs, sbcs(2, BusyClr));
    rd_chk(Sbcs, 0, "sbbusyerror cleared", BusyClr);
  endtask
endclass
