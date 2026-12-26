// File: sysdbg_sba_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// SBA 8 và 16 bit: byte enable, dịch lane; 40 truy cập ngẫu nhiên có trễ, so với bộ nhớ mô hình.
class sysdbg_sba_corner_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_sba_corner_seq)
  function new(string name = "sysdbg_sba_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] a, v, d;
    byte unsigned mdl[256];
    bit [3:0] be;
    int unsigned sz;
    activate();
    repeat (40) begin
      sba.gnt_delay = rnd_range(0, 3);
      sba.rsp_delay = rnd_range(0, 3);
      sz = rnd_range(0, 2);
      a = (rnd_range(0, 255) >> sz) << sz;
      v = rnd();
      if (rnd_pct(60)) begin
        wr(Sbcs, sbcs(sz));
        wr(Sbaddr, 32'h2000_0000 + a);
        wr(Sbdata, v);
        sba_idle();
        be = ((1 << (1 << sz)) - 1) << a[1:0];
        sbx.chk_eq(sba.last[35:32], be, "byte enable");
        for (int i = 0; i < (1 << sz); i++) mdl[a+i] = v[8*i+:8];
      end else begin
        wr(Sbcs, sbcs(sz, RdOnAddr));
        wr(Sbaddr, 32'h2000_0000 + a);
        sba_idle();
        rd(Sbdata, d);
        for (int i = 0; i < (1 << sz); i++)
        sbx.chk_eq(d[8*i+:8], mdl[a+i], $sformatf("read 0x%0h size %0d", a + i, sz));
      end
    end
    rd_chk(Sbcs, 0, "no error", 7 << 12);
  endtask
endclass
