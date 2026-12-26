// File: axi_apb_bridge_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc, ghi, burst ngẫu nhiên với valid/ready và chờ ngẫu nhiên; reset giữa chừng.
class axi_apb_bridge_random_corner_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_random_corner_seq)
  function new(string name = "axi_apb_bridge_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    env_h.rsp_h.max_wait = 5;
    env_h.axi_h.drv.valid_pct = 60;
    env_h.axi_h.drv.ready_pct = 50;
    repeat (120) begin
      bit [31:0] a = 32'h600 + 4 * rnd_range(0, 15);
      if (rnd_pct(15)) go(one(rnd_pct(50), a, rnd_range(1, 6)), 2);
      else if (rnd_pct(50) || !env_h.rsp_h.mem.exists(a)) go(one(1, a));
      else rd_exp(a, env_h.rsp_h.mem[a]);
    end
    cfg.ctrl_vif.do_reset(3);
    clk_n(3);
    go(one(1, 32'h700));
  endtask
endclass
