// File: ibex_wrapper_prog_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Ráp chương trình: lệnh, bảng vector, trình xử lý trap, dấu kết thúc.
class ibex_wrapper_prog_base_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(ibex_wrapper_prog_base_seq)
  ibex_wrapper_env        env_h;
  ibex_wrapper_config     cfg;
  ibex_wrapper_scoreboard sbx;

  function new(string name = "ibex_wrapper_prog_base_seq");
    super.new(name);
  endfunction

  function void bind_env(ibex_wrapper_env e);
    env_h = e;
    cfg   = e.cfg;
    sbx   = e.sb_h;
    imem  = e.i_h.drv;
    dmem  = e.d_h.drv;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  // x1 = Data; x26 = con trỏ danh sách trap {mcause, mepc}; x31 = bước cộng vào mepc khi trả về từ ngoại lệ
  localparam bit [31:0] Prog = 32'h2000, Data = 32'h1000, Traps = 32'h1800, Done = 32'h17FC, Vec = 32'h200;
  axi_slave_driver imem, dmem;
  ins_t p[$];
  int unsigned n_trap;

  function void op(ins_t i);
    p.push_back(i);
  endfunction

  function void li(bit [4:0] rd, bit [31:0] v);
    bit [31:0] hi = v + 32'h800;
    op(lui(rd, hi[31:12]));
    op(addi(rd, rd, v[11:0]));
  endfunction

  function void put(bit [31:0] a, ins_t i);
    imem.poke(a, i);
  endfunction

  // Trình xử lý: ghi mcause, mepc vào danh sách; ngoại lệ thì mepc += x31
  function void handler(bit [31:0] at, bit exc);
    ins_t h[$];
    h.push_back(csrr(28, Mcause));
    h.push_back(csrr(29, Mepc));
    h.push_back(sw(28, 26, 0));
    h.push_back(sw(29, 26, 4));
    h.push_back(addi(26, 26, 8));
    if (exc) h.push_back(alu(0, 29, 29, 31));
    if (exc) h.push_back(csrrw(0, Mepc, 29));
    h.push_back(Mret);
    foreach (h[i]) put(at + 4 * i, h[i]);
  endfunction

  // Mở đầu chung: bảng vector (ngoại lệ về BASE, ngắt k về BASE + 4k), x1, x26, x31, mtvec
  function void prologue();
    for (int k = 0; k < 32; k++)
    put(Vec + 4 * k, jal(0, 21'((k == 0 ? 32'h340 : 32'h300) - Vec - 4 * k)));
    handler(32'h300, 0);
    handler(32'h340, 1);
    li(1, Data);
    li(26, Traps);
    li(31, 4);
    li(30, Vec);
    op(csrrw(0, Mtvec, 30));
  endfunction

  // Ghi dấu kết thúc rồi đứng yên
  function void epilogue();
    li(30, 32'hD0D0);
    op(sw(30, 1, 12'h7FC));
    op(jal(0, 0));
  endfunction
endclass
