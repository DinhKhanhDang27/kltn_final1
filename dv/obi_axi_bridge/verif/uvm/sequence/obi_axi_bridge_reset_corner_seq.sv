// File: obi_axi_bridge_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset khi đang chờ đáp ứng: rảnh trở lại, không có rvalid thừa, chạy tiếp bình thường.
class obi_axi_bridge_reset_corner_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_reset_corner_seq)
  function new(string name = "obi_axi_bridge_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] r;
    bit e;
    cfg.axi_vif.chk_en = 0;
    for (int w = 0; w < 2; w++) begin
      mem.stall_r = 1;
      mem.stall_b = 1;
      sbx.exp.push_back({w[0], 32'h80});
      fork
        obi.access(w[0], 32'h80, 5, 4'hF, r, e);
        clk_n(10);
      join_any
      disable fork;
      cfg.ctrl_vif.req <= 0;
      cfg.ctrl_vif.do_reset(3);
      mem.stall_r = 0;
      mem.stall_b = 0;
      clk_n(10);
      wr(32'h84, 32'h1234);
      rd(32'h84, 32'h1234);
    end
  endtask
endclass
