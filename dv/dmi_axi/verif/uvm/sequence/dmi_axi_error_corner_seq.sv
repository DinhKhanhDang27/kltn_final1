// File: dmi_axi_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lỗi dính chặn giao dịch mới, không chốt dữ liệu, không tăng địa chỉ; sbbusyerror; w1c từng cờ.
class dmi_axi_error_corner_seq extends dmi_axi_base_seq;
  `uvm_object_utils(dmi_axi_error_corner_seq)
  function new(string name = "dmi_axi_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    mem.err_resp[32'h300>>2] = 2;
    mem.poke(32'h300, 32'hBAD);
    wr(Dmcontrol, 1);
    wr(Sbcs, RdOnAddr | AutoInc | Acc32);
    wr(Sbaddr, 32'h300);
    err_chk(7, 0, "read error");
    rd_chk(Sbdata, 0, "error data not latched");
    rd_chk(Sbaddr, 32'h300, "no increment on error");
    wr(Sbcs, RdOnAddr | Acc32);
    wr(Sbaddr, 32'h400);
    wr(Sbdata, 1);
    bus_chk(1, "blocked while sberror set");
    err_chk(7, 0, "sberror sticky");
    wr(Sbcs, Acc32 | 32'h7000);
    mem.stall_b = 1;
    wr(Sbdata, 2);
    wr(Sbdata, 3);
    wr(Sbaddr, 32'h500);
    rd_chk(Sbcs, 1 << 21, "busy while waiting B", 1 << 21);
    mem.stall_b = 0;
    err_chk(0, 1, "sbbusyerror");
    rd_chk(Sbaddr, 32'h400, "address kept while busy");
    wr(Sbdata, 4);
    bus_chk(2, "blocked while sbbusyerror set");
    wr(Sbcs, Acc32 | (1 << 22));
    err_chk(0, 0, "flags cleared");
    wr(Sbdata, 5);
    idle();
    sbx.chk_eq(mem.peek(32'h400), 5, "works after clear");
    // từng loại truy cập khi bận phải tự đặt sbbusyerror
    for (int k = 0; k < 3; k++) begin
      bit [31:0] d;
      mem.stall_b = 1;
      wr(Sbdata, 10 + k);
      case (k)
        0: wr(Sbdata, 3);
        1: wr(Sbaddr, 32'h500);
        default: rd(Sbdata, d);
      endcase
      mem.stall_b = 0;
      err_chk(0, 1, $sformatf("busy access type %0d", k));
      wr(Sbcs, Acc32 | (1 << 22));
    end
  endtask
endclass
