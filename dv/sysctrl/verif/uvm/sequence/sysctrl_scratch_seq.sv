// File: sysctrl_scratch_seq.sv
// Tác giả: Phạm Chí Đạt
// SCRATCH giữ qua reset hệ thống và mất sau reset nguồn.
class sysctrl_scratch_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_scratch_seq)
  function new(string name = "sysctrl_scratch_seq");
    super.new(name);
  endfunction

  task body();
    wr(SCRATCH0, 32'hDEAD_BEEF);
    wr(SCRATCH1, 32'h1234_5678);
    for (int s = 0; s < 3; s++) begin
      wait_up();
      if (s == 2) wr(SOFT_RESET, 32'hA5);
      else src_pulse(s[0]);
      clk_n(2);
      rd_chk(SCRATCH0, 32'hDEAD_BEEF, "SCRATCH0 during system reset");
      wait_up();
      rd_chk(SCRATCH1, 32'h1234_5678, "SCRATCH1 after system reset");
    end
    cfg.ctrl_vif.do_reset(2);
    rd_chk(SCRATCH0, 0, "SCRATCH0 cleared by power-on");
    rd_chk(SCRATCH1, 0, "SCRATCH1 cleared by power-on");
  endtask
endclass
