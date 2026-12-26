// File: sysctrl_cause_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Nhiều nguồn cùng lúc, w1c từng bit, ghi 0 không xóa, nguồn đang giữ thắng lệnh xóa.
class sysctrl_cause_corner_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_cause_corner_seq)
  function new(string name = "sysctrl_cause_corner_seq");
    super.new(name);
  endfunction

  task body();
    wait_up();
    {cfg.ctrl_vif.wdt, cfg.ctrl_vif.ndm} <= 2'b11;
    clk_n(1);
    {cfg.ctrl_vif.wdt, cfg.ctrl_vif.ndm} <= 2'b00;
    clk_n(1);
    rd_chk(RESET_CAUSE, 4'b1011, "por, wdt, dm together");
    wr(RESET_CAUSE, 0);
    rd_chk(RESET_CAUSE, 4'b1011, "write 0 keeps");
    wr(RESET_CAUSE, 4'b0010);
    rd_chk(RESET_CAUSE, 4'b1001, "clear one bit");
    cfg.ctrl_vif.wdt <= 1;
    clk_n(1);
    wr(RESET_CAUSE, 15);
    rd_chk(RESET_CAUSE, 4'b0010, "active source wins over clear");
    cfg.ctrl_vif.wdt <= 0;
    wait_up();
    cfg.ctrl_vif.do_reset(3);
    rd_chk(RESET_CAUSE, 1, "power-on reset leaves por only");
  endtask
endclass
