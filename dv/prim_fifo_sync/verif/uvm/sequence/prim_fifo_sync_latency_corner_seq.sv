// File: prim_fifo_sync_latency_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Phần tử đầu chỉ thấy sau 2 chu kỳ kể từ lần ghi; dữ liệu giữ khi rready = 0.
class prim_fifo_sync_latency_corner_seq extends prim_fifo_sync_base_seq;
  `uvm_object_utils(prim_fifo_sync_latency_corner_seq)
  function new(string name = "prim_fifo_sync_latency_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_fifo_sync_item t;
    bit [63:0] v = rdat();
    cyc(1, v, 1, 0, t);
    cyc(0, 0, 0, 0, t);
    sbx.chk_eq(t.rvalid, 0, "not visible one cycle after write");
    repeat (4) begin
      cyc(0, 0, 0, 0, t);
      sbx.chk_eq({t.rvalid, t.rdata}, {1'b1, v}, "head held without rready");
    end
    drain(1);
    idle(2);
  endtask
endclass
