// File: sysdbg_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa giao dịch DMI và khi có lỗi dính: DTM về trạng thái sạch.
class sysdbg_reset_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_reset_corner_seq)
  function new(string name = "sysdbg_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    env_h.dm_h.resp_of[1] = 2;
    dmi(2, 1, 1);
    for (int i = 0; i < 4; i++) begin
      if (i > 0) begin
        env_h.dm_h.hold = 1;
        dmi(1, 4, 0, 0);
        clk_n(3 * i);
      end
      cfg.ctrl_vif.do_reset(4);
      env_h.dm_h.hold = 0;
      clk_n(12);
      dmistat(0);
      dmi(0);
      sbx.chk_eq({cap.op, cap.addr, cap.data}, 0, "clean DMI register");
      dmi_wr(4, 32'h44 + i);
      dmi_rd_chk(4, 32'h44 + i);
    end
  endtask
endclass
