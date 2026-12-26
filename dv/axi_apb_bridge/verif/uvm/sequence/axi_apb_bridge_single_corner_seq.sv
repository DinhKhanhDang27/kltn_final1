// File: axi_apb_bridge_single_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Strobe từng byte, W tới trước AW, địa chỉ lệch và địa chỉ lớn nhất, ngoại vi chờ dài.
class axi_apb_bridge_single_corner_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_single_corner_seq)
  function new(string name = "axi_apb_bridge_single_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t;
    env_h.rsp_h.max_wait = 12;
    env_h.rsp_h.mem[32'h20] = 0;
    for (int s = 0; s < 16; s++) begin
      t = one(1, 32'h20);
      t.strb[0] = 4'(s);
      t.w_first = s[0];
      go(t);
      rd_exp(32'h20, env_h.rsp_h.mem[32'h20]);
    end
    go(one(1, 32'h0000_0123));
    go(one(1, 32'hFFFF_FFFC));
    rd_exp(32'hFFFF_FFFC, env_h.rsp_h.mem[32'hFFFF_FFFC]);
  endtask
endclass
