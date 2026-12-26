// File: sysdbg_hardreset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// dmihardreset hủy giao dịch treo, xóa lỗi dính, phát một xung dmi_rst_no; phản hồi đến sát lúc hủy.
class sysdbg_hardreset_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_hardreset_corner_seq)
  function new(string name = "sysdbg_hardreset_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [63:0] d;
    env_h.dm_h.hold = 1;
    dmi(1, 5, 0, 0);
    dtmcs(1 << 17, d);
    sbx.chk_eq(env_h.dm_h.n_rst, 1, "one reset pulse");
    env_h.dm_h.hold = 0;
    dmistat(0);
    dmi_wr(5, 32'hABCD_1234);
    dmi_rd_chk(5, 32'hABCD_1234);
    dtmcs(1 << 16, d);
    sbx.chk_eq(env_h.dm_h.n_rst, 1, "dmireset gives no pulse");
    for (int k = 0; k < 8; k++) begin
      env_h.dm_h.hold = 1;
      dmi(1, 3, 0, 0);
      clk_n(8);
      fork
        dtmcs(3 << 16, d);
        begin
          @(env_h.jtag_h.updated);
          clk_n(k);
          env_h.dm_h.hold = 0;
        end
      join
      clk_n(40);
      dmi_wr(3, 32'h1000 + k);
      dmi_rd_chk(3, 32'h1000 + k);
      dmistat(0);
    end
    sbx.chk_eq(env_h.dm_h.n_rst, 9, "one pulse per hard reset");
  endtask
endclass
