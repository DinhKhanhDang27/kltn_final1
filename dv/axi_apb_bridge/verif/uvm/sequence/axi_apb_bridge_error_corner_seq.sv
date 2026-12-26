// File: axi_apb_bridge_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Lỗi xen kẽ thành công, đọc và ghi, có chờ: mã lỗi không dính sang giao dịch sau.
class axi_apb_bridge_error_corner_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_error_corner_seq)
  function new(string name = "axi_apb_bridge_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    bit e;
    env_h.rsp_h.max_wait = 3;
    for (int i = 0; i < 8; i++) if (i % 2) env_h.rsp_h.err[32'h200+4*i] = 1;
    repeat (40) begin
      bit [31:0] a = 32'h200 + 4 * rnd_range(0, 7);
      e = env_h.rsp_h.err.exists(a);
      if (rnd_pct(50)) go(one(1, a), e ? 2 : 0);
      else begin
        if (!env_h.rsp_h.mem.exists(a)) env_h.rsp_h.mem[a] = rnd();
        rd_exp(a, e ? 0 : env_h.rsp_h.mem[a], e ? 2 : 0);
      end
    end
  endtask
endclass
