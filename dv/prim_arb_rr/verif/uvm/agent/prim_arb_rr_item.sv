// File: prim_arb_rr_item.sv
// Tác giả: Phạm Chí Đạt
// Một chu kỳ đầu vào của bộ phân xử.
class prim_arb_rr_item extends uvm_sequence_item;
  `uvm_object_utils(prim_arb_rr_item)
  bit [63:0] req;
  bit        lock;
  bit        ack;
  bit [63:0] gnt;  // quan sát được trong chu kỳ đó
  bit [ 5:0] idx;
  bit        vld;
  function new(string name = "prim_arb_rr_item");
    super.new(name);
  endfunction
endclass
