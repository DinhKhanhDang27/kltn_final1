// File: axi_mem_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình bộ nhớ word: tính mã đáp ứng và dữ liệu mong đợi của từng giao dịch AXI theo spec.
class axi_mem_scoreboard extends dv_scoreboard;
  `uvm_component_utils(axi_mem_scoreboard)
  axi_mem_config cfg;
  bit [31:0] mem[int unsigned];

  function new(string name, uvm_component parent);
    super.new(name, parent);

  endfunction

  function bit bad_type(axi_item t);
    return t.burst != 1 || t.size != 2;
  endfunction

  // Dữ liệu của init.hex: cùng công thức với dv/axi_mem/gen_init_hex.py
  function void load_init(string path);
    bit [31:0] w[256];
    $readmemh(path, w);
    foreach (w[i]) mem[i] = w[i];
  endfunction

  function void chk_write(axi_item t);
    bit [1:0] exp = (cfg.ReadOnly || bad_type(t)) ? 2 : 0;
    int unsigned wa;
    for (int i = 0; i <= t.len; i++) begin
      wa = t.addr[23:2] + i;
      if (exp != 2 && wa >= cfg.DepthWords) exp = 3;
      if (exp == 0)
        for (int b = 0; b < 4; b++) if (t.strb[i][b]) mem[wa][8*b+:8] = t.data[i][8*b+:8];
    end
    chk_eq(t.resp.size(), 1, "one B response");
    chk_eq(t.worst(), exp, $sformatf("BRESP of 0x%0h len %0d", t.addr, t.len));
  endfunction

  function void chk_read(axi_item t);
    bit [1:0] exp;
    int unsigned wa;
    chk_eq(t.data.size(), t.len + 1, "number of R beats");
    foreach (t.data[i]) begin
      wa  = t.addr[23:2] + i;
      exp = bad_type(t) ? 2 : wa >= cfg.DepthWords ? 3 : 0;
      chk_eq(t.resp[i], exp, $sformatf("RRESP beat %0d", i));
      if (exp != 0) chk_eq(t.data[i], 0, "error data is zero");
      else if (mem.exists(wa)) chk_eq(t.data[i], mem[wa], $sformatf("RDATA word %0d", wa));
    end
  endfunction
endclass
