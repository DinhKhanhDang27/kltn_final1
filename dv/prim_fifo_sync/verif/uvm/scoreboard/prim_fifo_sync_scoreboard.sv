// File: prim_fifo_sync_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình hàng đợi theo chu kỳ: depth, wready, rvalid (trễ ghi → đọc 2 chu kỳ) và dữ liệu đầu hàng.
class prim_fifo_sync_scoreboard extends dv_scoreboard;
  `uvm_component_utils(prim_fifo_sync_scoreboard)
  uvm_analysis_imp #(prim_fifo_sync_item, prim_fifo_sync_scoreboard) imp;
  prim_fifo_sync_config cfg;
  bit [63:0] q[$];
  longint unsigned born[$];  // chu kỳ ghi của từng phần tử
  longint unsigned n;
  int unsigned pushed, popped;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    imp = new("imp", this);
  endfunction

  function void model_reset();
    q.delete();
    born.delete();
  endfunction

  function void write(prim_fifo_sync_item t);
    bit exp_valid = q.size() > 0 && (n - born[0] >= 2);
    chk_eq(t.depth, q.size(), "depth_o");
    chk_eq(t.wready, q.size() < cfg.Depth, "wready_o");
    chk_eq(t.rvalid, exp_valid, "rvalid_o");
    if (exp_valid) chk_eq(t.rdata, q[0], "rdata_o");
    if (t.clr) model_reset();
    else begin
      bit do_push = t.wvalid && (q.size() < cfg.Depth);
      if (exp_valid && t.rready) begin
        void'(q.pop_front());
        void'(born.pop_front());
        popped++;
      end
      if (do_push) begin
        q.push_back(t.wdata);
        born.push_back(n);
        pushed++;
      end
    end
    n++;
  endfunction
endclass
