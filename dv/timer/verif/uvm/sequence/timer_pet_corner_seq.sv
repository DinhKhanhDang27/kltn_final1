// File: timer_pet_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Quét pet quanh BITE: tới trước hoặc cùng cạnh thì cứu được; pet sai không cứu, BADPET bão hòa 255.
class timer_pet_corner_seq extends timer_base_seq;
  `uvm_object_utils(timer_pet_corner_seq)
  function new(string name = "timer_pet_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned saved = 0, lost = 0;
    for (int unsigned d = 40; d < 56; d++) begin
      wdt_start(20, 50);
      clk_n(d);
      wr(WDT_PET, Magic);
      clk_n(3);
      if (cfg.ctrl_vif.wdt_rst) lost++;
      else saved++;
      cfg.ctrl_vif.do_reset(2);
    end
    sb.chk(saved > 0 && lost > 0, "both sides of the race seen");
    wdt_start(300, 600);
    wr(WDT_PET, Magic ^ 32'h1);
    wr(WDT_PET, Magic ^ 32'h8000_0000);
    wr(WDT_PET, 0);
    rd_chk(WDT_BADPET, 3, "bad pets counted");
    rd_chk(INTR_STATE, 8, "badpet flag");
    repeat (260) wr(WDT_PET, 32'h1234_5678, 4'hF, 0, 1);
    rd_chk(WDT_BADPET, 255, "BADPET saturates");
    clk_n(200);
    sb.chk_eq(cfg.ctrl_vif.wdt_rst, 1, "bad pets do not prevent bite");
  endtask
endclass
