// File: ibex_wrapper_reset_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Reset giữa chương trình: valid hạ, CPU chạy lại từ đầu và ra cùng kết quả.
class ibex_wrapper_reset_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_reset_corner_seq)
  function new(string name = "ibex_wrapper_reset_corner_seq");
    super.new(name);
  endfunction

  task body();
    prologue();
    for (int i = 0; i < 40; i++) begin
      op(addi(2, 2, 3));
      op(sw(2, 1, 12'(4 * i)));
    end
    op(sw(2, 1, 12'h400));
    epilogue();
    for (int i = 0; i < 6; i++) begin
      start_cpu();
      clk_n(60 + 37 * i);
      cfg.ctrl_vif.rst_n <= 0;
      clk_n(2);
      sbx.chk_eq({cfg.i_vif.arvalid, cfg.d_vif.arvalid, cfg.d_vif.awvalid, cfg.d_vif.wvalid}, 0,
                 "valids low in reset");
    end
    run_prog();
    sbx.chk_eq(sbx.first_fetch, 32'h80, "restart from boot address");
    mem_chk(Data + 32'h9C, dmem.peek(Data + 32'h400), "same final value");
  endtask
endclass
