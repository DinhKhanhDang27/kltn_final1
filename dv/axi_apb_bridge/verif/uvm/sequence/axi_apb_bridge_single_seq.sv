// File: axi_apb_bridge_single_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi đơn rồi đọc lại, đủ strobe, prot, ID.
class axi_apb_bridge_single_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_single_seq)
  function new(string name = "axi_apb_bridge_single_seq");
    super.new(name);
  endfunction

  task body();
    axi_item t;
    for (int i = 0; i < 16; i++) begin
      t = one(1, 32'h4000_0000 + 4 * i);
      go(t);
      rd_exp(t.addr, t.data[0]);
    end
  endtask
endclass
