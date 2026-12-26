// File: axi_xbar_fair_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi master cùng ghi rồi cùng đọc slave 0 liên tục: round-robin, không ai bị bỏ qua.
class axi_xbar_fair_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_fair_corner_seq)
  function new(string name = "axi_xbar_fair_corner_seq");
    super.new(name);
  endfunction

  bit write_dir;
  task one_master(int m);
    axi_item q[$];
    for (int i = 0; i < 12; i++) begin
      q.push_back(mk(write_dir, (m << 8) | (4 * i), 0, rid()));
      start_t(m, q[i]);
    end
    foreach (q[i]) fin(q[i], 0);
  endtask

  task body();
    for (int d = 0; d < 2; d++) begin
      write_dir = d[0];
      sbx.grant.delete();
      all_masters();
      sb.chk_eq(sbx.grant.size(), 12 * cfg.M, "grants at slave 0");
      for (int i = 0; i + cfg.M <= sbx.grant.size(); i++) begin
        int cnt[8] = '{default: 0};
        int unsigned worst = 0;
        for (int k = 0; k < cfg.M; k++) begin
          cnt[sbx.grant[i+k]]++;
          if (cnt[sbx.grant[i+k]] > worst) worst = cnt[sbx.grant[i+k]];
        end
        sb.chk(worst <= 2 || cfg.M == 1, $sformatf(
               "window at %0d: one master got %0d grants", i, worst));
      end
    end
  endtask
endclass
