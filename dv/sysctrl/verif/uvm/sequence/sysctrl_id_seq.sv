// File: sysctrl_id_seq.sv
// Tác giả: Phạm Chí Đạt
// ID, VERSION, TARGET đúng giá trị theo tham số.
class sysctrl_id_seq extends sysctrl_base_seq;
  `uvm_object_utils(sysctrl_id_seq)
  function new(string name = "sysctrl_id_seq");
    super.new(name);
  endfunction

  task body();
    rd_chk(ID, 32'h5359_5343, "ID");
    rd_chk(VERSION, 32'h0001_0000, "VERSION 1.0.0");
    rd_chk(TARGET, (cfg.ResetCycles << 16) | 32'hF00 | cfg.SocTarget, "TARGET");
    rd_chk(SOFT_RESET, 0, "SOFT_RESET reads 0");
    rd_chk(RESET_CAUSE, 1, "cause por after power-on");
  endtask
endclass
