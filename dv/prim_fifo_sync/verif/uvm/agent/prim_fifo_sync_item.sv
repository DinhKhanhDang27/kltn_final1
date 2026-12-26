// File: prim_fifo_sync_item.sv
// Tác giả: Phạm Chí Đạt
// Một chu kỳ của hai phía FIFO.
class prim_fifo_sync_item extends uvm_sequence_item;
  `uvm_object_utils(prim_fifo_sync_item)
  bit          wvalid, rready,                        clr;
  bit   [63:0] wdata;
  bit          wready, rvalid;  // quan sát được
  logic [63:0] rdata;
  bit   [15:0] depth;
  function new(string name = "prim_fifo_sync_item");
    super.new(name);
  endfunction
endclass
