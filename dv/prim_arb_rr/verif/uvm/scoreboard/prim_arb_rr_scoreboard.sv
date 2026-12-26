// File: prim_arb_rr_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình round-robin độc lập: so gnt, idx, vld mỗi chu kỳ.
class prim_arb_rr_scoreboard extends dv_scoreboard;
  `uvm_component_utils(prim_arb_rr_scoreboard)
  uvm_analysis_imp #(prim_arb_rr_item, prim_arb_rr_scoreboard) imp;
  prim_arb_rr_config cfg;
  int unsigned last;
  int unsigned grants[64];

  function new(string name, uvm_component parent);
    super.new(name, parent);
    imp = new("imp", this);
  endfunction

  function void model_reset();
    last = cfg.N - 1;
    foreach (grants[i]) grants[i] = 0;
  endfunction

  function void start_of_simulation_phase(uvm_phase phase);
    model_reset();
  endfunction

  // Bên thắng theo spec; -1 khi không ai được cấp
  function int winner(bit [63:0] req, bit lock);
    if (lock) return req[last] ? last : -1;
    for (int unsigned k = 1; k <= cfg.N; k++) if (req[(last+k)%cfg.N]) return (last + k) % cfg.N;
    return -1;
  endfunction

  function void write(prim_arb_rr_item t);
    int w = winner(t.req, t.lock);
    chk_eq(t.vld, w >= 0, "vld_o");
    chk_eq(t.gnt, w >= 0 ? 64'd1 << w : 0, "gnt_o");
    chk_eq(t.idx, w >= 0 ? w : 0, "idx_o");
    if (w >= 0 && t.ack) begin
      last = w;
      grants[w]++;
    end
  endfunction
endclass
