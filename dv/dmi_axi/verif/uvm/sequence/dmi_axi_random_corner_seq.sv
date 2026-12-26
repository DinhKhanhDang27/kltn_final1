// File: dmi_axi_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi đọc SBA ngẫu nhiên với bộ nhớ và DMI chậm, so bộ nhớ mô hình.
class dmi_axi_random_corner_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_random_corner_seq)
  function new(string name = "dmi_axi_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] ref_mem[16], a;
    mem.ready_pct = 50;
    mem.valid_pct = 50;
    foreach (ref_mem[i]) begin
      ref_mem[i] = rnd();
      mem.poke(4 * i, ref_mem[i]);
    end
    wr(Dmcontrol, 1);
    repeat (80) begin
      int unsigned k = rnd_range(0, 15);
      dmi.resp_delay = rnd_range(0, 3);
      if (rnd_pct(50)) begin
        ref_mem[k] = rnd();
        wr(Sbcs, Acc32);
        wr(Sbaddr, 4 * k);
        wr(Sbdata, ref_mem[k]);
        idle();
      end else begin
        wr(Sbcs, RdOnAddr | Acc32);
        wr(Sbaddr, 4 * k);
        idle();
        rd_chk(Sbdata, ref_mem[k], "random read");
      end
    end
    foreach (ref_mem[i]) sbx.chk_eq(mem.peek(4 * i), ref_mem[i], "final memory");
  endtask
endclass
