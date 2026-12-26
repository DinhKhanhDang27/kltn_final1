// File: axi_mem_single_seq.sv
// Tác giả: Phạm Chí Đạt
// Ghi rồi đọc từng word, từng byte strobe, mọi ID.
class axi_mem_single_seq extends axi_mem_base_seq;
  `uvm_object_utils(axi_mem_single_seq)
  function new(string name = "axi_mem_single_seq");
    super.new(name);
  endfunction

  task axi_strb(bit [31:0] addr, bit [3:0] s);
    axi_item t = mk(1, addr);
    t.strb[0] = s;
    go(t);
    burst_rd(addr, 0);
  endtask

  task body();
    for (int i = 0; i < 16; i++) begin
      burst_wr(4 * i, 0);
      burst_rd(4 * i, 0);
    end
    for (int s = 0; s < 16; s++) axi_strb(4 * s, 4'(s));
    for (int unsigned id = 0; id < (1 << cfg.IdWidth); id += (cfg.IdWidth > 4 ? 7 : 1)) begin
      go(mk(1, 32'h100, 0, id));
      go(mk(0, 32'h100, 0, id));
    end
  endtask
endclass
