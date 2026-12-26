// File: dmi_axi_sba_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Tự tăng địa chỉ, đọc nối tiếp bằng readondata, địa chỉ quay vòng; bộ nhớ chậm.
class dmi_axi_sba_corner_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_sba_corner_seq)
  function new(string name = "dmi_axi_sba_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit [31:0] d[8];
    mem.ready_pct = 40;
    mem.valid_pct = 40;
    wr(Dmcontrol, 1);
    wr(Sbcs, AutoInc | Acc32);
    wr(Sbaddr, 32'h100);
    foreach (d[i]) begin
      d[i] = rnd();
      wr(Sbdata, d[i]);
      idle();
    end
    rd_chk(Sbaddr, 32'h120, "address after 8 writes");
    wr(Sbcs, RdOnAddr | RdOnData | AutoInc | Acc32);
    wr(Sbaddr, 32'h100);
    foreach (d[i]) begin
      idle();
      rd_chk(Sbdata, d[i], "streamed read");
    end
    idle();
    rd_chk(Sbaddr, 32'h124, "address after streamed read");
    bus_chk(17, "bus accesses");
    wr(Sbcs, AutoInc | Acc32);
    wr(Sbaddr, 32'hFFFF_FFFC);
    wr(Sbdata, 1);
    idle();
    rd_chk(Sbaddr, 0, "address wraps");
  endtask
endclass
