// File: obi_axi_bridge_error_seq.sv
// Tác giả: Phạm Chí Đạt
// SLVERR và DECERR khi đọc, ghi đều báo err_o.
class obi_axi_bridge_error_seq extends obi_axi_bridge_base_seq;
  `uvm_object_utils(obi_axi_bridge_error_seq)
  function new(string name = "obi_axi_bridge_error_seq");
    super.new(name);
  endfunction

  task body();
    mem.err_resp[32'h100>>2] = 2;
    mem.err_resp[32'h104>>2] = 3;
    wr(32'h100, 1, 4'hF, 1);
    rd(32'h100, 0, 1);
    wr(32'h104, 1, 4'hF, 1);
    rd(32'h104, 0, 1);
    counts();
  endtask
endclass
