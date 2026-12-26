// File: prim_arb_rr_random_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// req, lock, ack ngẫu nhiên ở nhiều mức tải, so mô hình từng chu kỳ.
class prim_arb_rr_random_corner_seq extends prim_arb_rr_base_seq;
  `uvm_object_utils(prim_arb_rr_random_corner_seq)
  function new(string name = "prim_arb_rr_random_corner_seq");
    super.new(name);
  endfunction

  task body();
    prim_arb_rr_item t;
    int unsigned p[5][3] = '{
        '{90, 0, 100},
        '{50, 30, 70},
        '{20, 50, 50},
        '{100, 10, 90},
        '{5, 20, 50}
    };
    bit [63:0] r;
    foreach (p[i])
      repeat (800) begin
        for (int unsigned b = 0; b < cfg.N; b++) r[b] = rnd_pct(p[i][0]);
        cyc(r & all_req(), rnd_pct(p[i][1]), rnd_pct(p[i][2]), t);
      end
    idle();
  endtask
endclass
