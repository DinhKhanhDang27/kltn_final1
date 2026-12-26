// File: sysdbg_sba_seq.sv
// Tác giả: Phạm Chí Đạt
// SBA 32 bit: ghi, đọc khi ghi địa chỉ, đọc liên tiếp tự tăng.
class sysdbg_sba_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_sba_seq)
  function new(string name = "sysdbg_sba_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d;
    activate();
    rd_chk(Sbcs, 32'h2004_0407, "sbcs reset value");
    wr(Sbcs, sbcs(2));
    wr(Sbaddr, 32'h2000_0040);
    wr(Sbdata, 32'hDEAD_BEEF);
    sba_idle();
    sbx.chk_eq(sba.last, {1'b1, 32'h2000_0040, 4'hF, 32'hDEAD_BEEF}, "bus write");
    rd_chk(Sbaddr, 32'h2000_0040, "no autoincrement");
    for (int i = 0; i < 4; i++) sba.put(32'h100 + 4 * i, 32'h1234_5678 * (i + 1));
    wr(Sbcs, sbcs(2, RdOnAddr | AutoInc | RdOnData));
    wr(Sbaddr, 32'h2000_0100);
    for (int i = 0; i < 4; i++) begin
      sba_idle();
      rd_chk(Sbdata, 32'h1234_5678 * (i + 1), $sformatf("stream read %0d", i));
    end
    sba_idle();
    rd_chk(Sbaddr, 32'h2000_0114, "autoincrement");
  endtask
endclass
