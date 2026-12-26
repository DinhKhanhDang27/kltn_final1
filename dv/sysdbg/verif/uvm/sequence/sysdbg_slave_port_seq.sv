// File: sysdbg_slave_port_seq.sv
// Tác giả: Phạm Chí Đạt
// Cổng slave: debug ROM khớp ảnh của upstream, HALTED và RESUMING đổi dmstatus, mã hart lạ bị bỏ qua.
class sysdbg_slave_port_seq extends sysdbg_dm_base_seq;
  `uvm_object_utils(sysdbg_slave_port_seq)
  function new(string name = "sysdbg_slave_port_seq");
    super.new(name);
  endfunction

  // Chép từ mảng mem trong vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom.sv
  bit [31:0] rom[40] = '{
      32'h0180006f,
      32'h00000013,
      32'h0840006f,
      32'h00000013,
      32'h0500006f,
      32'h00000013,
      32'h0ff0000f,
      32'h7b241073,
      32'h7b351073,
      32'h00000517,
      32'h00c55513,
      32'h00c51513,
      32'hf1402473,
      32'h10852023,
      32'h00a40433,
      32'h40044403,
      32'h00147413,
      32'h02041c63,
      32'hf1402473,
      32'h00a40433,
      32'h40044403,
      32'h00247413,
      32'hfa0418e3,
      32'hfd5ff06f,
      32'h00000517,
      32'h00c55513,
      32'h00c51513,
      32'h10052c23,
      32'h7b302573,
      32'h7b202473,
      32'h00100073,
      32'h10052423,
      32'h7b302573,
      32'h7b202473,
      32'ha79ff06f,
      32'hf1402473,
      32'h10852823,
      32'h7b302573,
      32'h7b202473,
      32'h7b200073
  };

  task body();
    bit [31:0] d;
    hart.enabled = 0;
    activate();
    for (int i = 0; i < 40; i++) begin
      hart.access(0, 32'h800 + 4 * i, 0, d);
      sbx.chk_eq(d, rom[i], $sformatf("debug ROM word %0d", i));
    end
    hart.access(0, 32'h400, 0, d);
    sbx.chk_eq(d[7:0], 0, "flags idle");
    hart.access(1, 32'h100, 0, d);
    rd_chk(Dmstatus, 32'h300, "halted", 32'hF00);
    hart.access(1, 32'h110, 0, d);
    rd_chk(Dmstatus, 32'hC00, "running", 32'hF00);
    hart.access(1, 32'h100, 1, d);
    rd_chk(Dmstatus, 32'hC00, "unknown hart ignored", 32'hF00);
  endtask
endclass
