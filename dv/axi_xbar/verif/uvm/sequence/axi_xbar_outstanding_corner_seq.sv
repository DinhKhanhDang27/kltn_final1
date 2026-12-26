// File: axi_xbar_outstanding_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Một master phát dồn tới nhiều slave: không deadlock, một đích mỗi hướng, dữ liệu đúng.
class axi_xbar_outstanding_corner_seq extends axi_xbar_base_seq;
  `uvm_object_utils(axi_xbar_outstanding_corner_seq)
  function new(string name = "axi_xbar_outstanding_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item w[$], r[$];
    foreach (env_h.slv_h[i]) env_h.slv_h[i].drv.valid_pct = 30;
    for (int i = 0; i < 24; i++) begin
      bit [31:0] a = ((i / 3 % cfg.S) << 24) | (4 * i);
      w.push_back(mk(1, a, 0, rid()));
      r.push_back(mk(0, a, 0, rid()));
    end
    foreach (w[i]) start_t(0, w[i]);
    foreach (w[i]) fin(w[i], 0);
    foreach (r[i]) start_t(0, r[i]);
    foreach (r[i]) begin
      fin(r[i], 0);
      sb.chk_eq(r[i].data[0], w[i].data[0], $sformatf("read %0d", i));
    end
  endtask
endclass
