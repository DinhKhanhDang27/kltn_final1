// File: sysdbg_dmi_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi rồi đọc DMI ở địa chỉ và dữ liệu biên; nop và op 3 không phát yêu cầu.
class sysdbg_dmi_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_dmi_seq)
  function new(string name = "sysdbg_dmi_seq");
    super.new(name);
  endfunction

  task body();
    bit [ 6:0] a[6] = '{0, 1, 5, 16, 30, 31};
    bit [31:0] v[6] = '{0, 32'hFFFF_FFFF, 32'h8000_0000, 1, 32'hA5A5_A5A5, 32'hDEAD_BEEF};
    foreach (a[i]) dmi_wr(a[i] | (cfg.Abits == 7 ? 7'h60 : 0), v[i]);
    foreach (a[i]) dmi_rd_chk(a[i] | (cfg.Abits == 7 ? 7'h60 : 0), v[i]);
    repeat (3) begin
      dmi(0, 7, '1);
      sbx.chk_eq(cap.op, 0, "nop status");
      dmi(3, 9, '1);
      sbx.chk_eq(cap.op, 0, "reserved op status");
    end
    dmistat(0);
  endtask
endclass
