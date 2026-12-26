// File: sysdbg_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// 150 lần quét ngẫu nhiên với trễ DM và địa chỉ lỗi, so với mô hình trạng thái dính.
class sysdbg_random_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_random_corner_seq)
  function new(string name = "sysdbg_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [1:0] err = 0, o;
    bit [6:0] a;
    bit [31:0] v, e_data = 0;
    bit rd_valid = 0;
    env_h.dm_h.resp_of[6]  = 2;
    env_h.dm_h.resp_of[13] = 3;
    repeat (150) begin
      env_h.dm_h.latency = rnd_range(1, 5);
      o = 2'(rnd());
      a = rnd_pct(15) ? (rnd_pct(50) ? 6 : 13) : 7'(rnd_range(0, 31));
      v = rnd();
      if (err != 0 && rnd_pct(50)) begin
        clear_err();
        err = 0;
        rd_valid = 0;
      end
      if (err != 0) dmi_ignored(o, a, v);
      else dmi(o, a, v);
      sbx.chk_eq(cap.op, err, "status");
      if (err == 0 && rd_valid) sbx.chk_eq(cap.data, e_data, "read data");
      if (err != 0) continue;
      if (o inside {1, 2}) begin
        rd_valid = (o == 1 && env_h.dm_h.resp_of[a] == 0);
        e_data = env_h.dm_h.mem[a];
        err = env_h.dm_h.resp_of[a];
      end
    end
  endtask
endclass
