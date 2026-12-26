// File: axi_xbar_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa lúc đang truyền: sau reset dùng lại bình thường, không còn trạng thái cũ.
class axi_xbar_reset_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_reset_corner_seq)
  function new(string name = "axi_xbar_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t;
    foreach (env_h.mst_h[i]) env_h.mst_h[i].mon.vif.chk_en = 0;
    foreach (env_h.slv_h[i]) env_h.slv_h[i].mon.vif.chk_en = 0;
    foreach (env_h.slv_h[i]) env_h.slv_h[i].drv.stall_r = 1;
    for (int m = 0; m < cfg.M; m++) begin
      t = mk(0, (m % cfg.S) << 24, cfg.BurstEn ? 7 : 0, rid());
      start_t(m, t);
    end
    clk_n(12);
    cfg.ctrl_vif.do_reset(4);
    foreach (env_h.slv_h[i]) env_h.slv_h[i].drv.stall_r = 0;
    clk_n(4);
    foreach (env_h.mst_h[i]) env_h.mst_h[i].mon.vif.chk_en = 1;
    foreach (env_h.slv_h[i]) env_h.slv_h[i].mon.vif.chk_en = 1;
    for (int m = 0; m < cfg.M; m++) for (int s = 0; s < cfg.S; s++) wr_rd(m, (s << 24) | (m << 8));
  endtask
endclass
