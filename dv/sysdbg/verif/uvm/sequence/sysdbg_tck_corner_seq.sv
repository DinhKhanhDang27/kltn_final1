// File: sysdbg_tck_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Tỉ lệ TCK và clk từ 2 tới 11, kể cả không nguyên: CDC không mất yêu cầu.
class sysdbg_tck_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_tck_corner_seq)
  function new(string name = "sysdbg_tck_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned p[7] = '{40, 64, 100, 142, 220, 42, 80};
    foreach (p[i]) begin
      cfg.ctrl_vif.tck_ns = p[i];
      idle_n = 800 / p[i] + 6;
      #(rnd_range(1, 19) * 1ns);
      repeat (12) begin
        bit [ 6:0] a = 7'(rnd_range(0, 31));
        bit [31:0] v = rnd();
        env_h.dm_h.latency = rnd_range(1, 4);
        dmi_wr(a, v);
        dmi_rd_chk(a, v);
      end
      dmistat(0);
    end
  endtask
endclass
