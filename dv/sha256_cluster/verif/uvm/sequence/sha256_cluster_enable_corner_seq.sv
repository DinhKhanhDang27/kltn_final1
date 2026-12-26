// File: sha256_cluster_enable_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// CTRL.en = 0 hoặc src_sel = 1 thì chặn AXIS; đọc RES_META khi rỗng không đổi RES_*.
class sha256_cluster_enable_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_enable_corner_seq)
  function new(string name = "sha256_cluster_enable_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] f;
    for (int c = 0; c < 4; c += (c == 0 ? 2 : 1)) begin
      wr(CTRL, c);
      if (c == 1) continue;
      cfg.axis_vif.chk_en = 0;
      cfg.axis_vif.tvalid <= 1;
      repeat (20) begin
        clk_n(1);
        sb.chk_eq(cfg.axis_vif.tready, 0, $sformatf("tready low with CTRL=%0d", c));
      end
      cfg.axis_vif.tvalid <= 0;
      clk_n(1);
      cfg.axis_vif.chk_en = 1;
    end
    wr(CTRL, 1);
    msg(rbytes(20), 44);
    msg(rbytes(30), 45);
    pops(2);
    rd_chk(RES_META, 0, "empty FIFO", 32'h8000_0000);
    rd_chk(RES_FRAME_ID, 45, "result registers kept");
    rd_chk(STATUS, 32'h1_0000, "idle and empty");
  endtask
endclass
