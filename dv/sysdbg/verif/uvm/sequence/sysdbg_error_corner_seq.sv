// File: sysdbg_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// DM trả lỗi 2 hoặc bận 3: trạng thái dính, lỗi đầu được giữ, dmireset mới chạy tiếp.
class sysdbg_error_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_error_corner_seq)
  function new(string name = "sysdbg_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    for (int code = 2; code < 4; code++) begin
      env_h.dm_h.resp_of[6] = 2'(code);
      dmi(2, 6, 1);
      dmi(0);
      sbx.chk_eq(cap.op, code, "DM response reported");
      dmistat(2'(code));
      dmi_ignored(2, 12, 32'h42);
      dmi_ignored(1, 12, 0);
      sbx.chk_eq(cap.op, code, "status is sticky");
      clear_err();
      dmi_wr(12, 32'h40 + code);
      dmi_rd_chk(12, 32'h40 + code);
    end
    env_h.dm_h.resp_of[6] = 2;
    env_h.dm_h.hold = 1;
    dmi(2, 6, 1, 0);
    env_h.dm_h.hold = 0;
    clk_n(40);
    dmi_ignored(2, 1, 1, 0);
    dmi_ignored(2, 1, 1, 0);
    dmistat(2);
  endtask
endclass
