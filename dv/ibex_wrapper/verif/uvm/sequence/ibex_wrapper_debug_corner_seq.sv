// File: ibex_wrapper_debug_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// debug_req_i đưa CPU tới địa chỉ debug ROM 0x1A110800 của Ibex.
class ibex_wrapper_debug_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_debug_corner_seq)
  function new(string name = "ibex_wrapper_debug_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned n;
    bit hit = 0;
    put(32'h1A11_0800, jal(0, 0));
    prologue();
    epilogue();
    run_prog();
    cfg.ctrl_vif.debug_req <= 1;
    for (n = 0; n < 300 && !hit; n++) begin
      clk_n(1);
      hit = cfg.i_vif.arvalid && cfg.i_vif.araddr == 32'h1A11_0800;
    end
    cfg.ctrl_vif.debug_req <= 0;
    sbx.chk(hit, "fetch from debug ROM");
  endtask
endclass
