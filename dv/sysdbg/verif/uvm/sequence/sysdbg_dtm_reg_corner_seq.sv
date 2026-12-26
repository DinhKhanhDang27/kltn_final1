// File: sysdbg_dtm_reg_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi IR chưa dùng chọn BYPASS; ghi bit khác của DTMCS không có tác dụng.
class sysdbg_dtm_reg_corner_seq extends sysdbg_base_seq;
  `uvm_object_utils(sysdbg_dtm_reg_corner_seq)
  function new(string name = "sysdbg_dtm_reg_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [63:0] d, p;
    for (int i = 0; i < 32; i++) begin
      if (i inside {1, 16, 17}) continue;
      p = {8'd0, 8'(rnd()), rnd()};
      scan(5'(i), p, 40, d);
      sbx.chk_eq(d, 40'(p << 1), $sformatf("IR 0x%0h is BYPASS", i));
    end
    dtmcs(32'h0000_FFFF, d);
    dtmcs(0, d);
    sbx.chk_eq(d, 32'h1001 | (cfg.Abits << 4), "DTMCS unchanged");
    sbx.chk_eq(sbx.n_req, 0, "no DMI request");
  endtask
endclass
