// File: axi_apb_bridge_burst_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Burst 2, 5, 256 beat bị từ chối SLVERR, không có truy cập APB; giao dịch đơn sau đó bình thường.
class axi_apb_bridge_burst_corner_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_burst_corner_seq)
  function new(string name = "axi_apb_bridge_burst_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned len[3] = '{1, 4, 255}, n0;
    axi_item t;
    foreach (len[i]) begin
      n0 = sbx.n_apb;
      go(one(1, 32'h300, len[i]), 2);
      t = one(0, 32'h300, len[i]);
      go(t, 2);
      foreach (t.data[k])
      sb.chk(t.data[k] == 0 && t.resp[k] == 2, "burst read beat is zero with SLVERR");
      sb.chk_eq(sbx.n_apb, n0, "no APB access for burst");
      go(one(1, 32'h304));
    end
  endtask
endclass
