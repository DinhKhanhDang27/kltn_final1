// File: sha256_cluster_msg_base_seq.sv
// Tác giả: Phạm Chí Đạt
// Phát message qua AXIS hoặc thanh ghi CPU.
class sha256_cluster_msg_base_seq extends apb_base_seq;
  `uvm_object_utils(sha256_cluster_msg_base_seq)
  sha256_cluster_env        env_h;
  sha256_cluster_config     cfg;
  sha256_cluster_scoreboard sbx;

  function new(string name = "sha256_cluster_msg_base_seq");
    super.new(name);
  endfunction

  function void bind_env(sha256_cluster_env e);
    env_h   = e;
    cfg     = e.cfg;
    sbx     = e.sb_h;
    apb_sqr = e.apb_h.sqr;
    sb      = e.sb_h;
  endfunction

  task clk_n(int unsigned n = 1);
    repeat (n) @(posedge cfg.ctrl_vif.clk);
  endtask

  typedef byte unsigned bytes_t[$];
  localparam bit [3:0] EProto = 1, EKey = 2, ECpu = 4, EMode = 8;

  function bytes_t rbytes(int unsigned n);
    repeat (n) rbytes.push_back(rnd());
  endfunction

  // Chỉ phát message, không khai báo kết quả
  task raw_send(bytes_t m, bit [31:0] frame, bit [15:0] stream, bit [1:0] mode, bit hm = 0,
                bit [1:0] slot = 0, int bad = -1);
    axis_item t = axis_item::type_id::create("t");
    t.data = m;
    t.user = {frame, stream, mode, hm, slot};
    t.bad_keep_beat = bad;
    t.bad_keep = 4'b0101;
    start_item(t, -1, env_h.axis_sqr);
    finish_item(t);
  endtask

  task msg(bytes_t m, bit [31:0] frame, bit [1:0] mode = 0, int slot = -1);
    sbx.expect_msg(m, frame, 16'(frame + 7), mode, slot);
    raw_send(m, frame, 16'(frame + 7), mode, slot >= 0, slot >= 0 ? 2'(slot) : 0);
  endtask

  // last_keep mặc định theo độ dài; FIFO CPU đầy thì chờ
  task cpu_msg(bytes_t m, bit [31:0] frame, bit [1:0] mode = 0, int slot = -1);
    int unsigned n = m.size() == 0 ? 1 : (m.size() + 3) / 4;
    bit [31:0] w;
    sbx.expect_msg(m, frame, 16'(frame + 7), mode, slot);
    wr(CPU_MSG_ID, frame);
    for (int unsigned i = 0; i < n; i++) begin
      w = 0;
      for (int unsigned b = 0; b < 4; b++) if (4 * i + b < m.size()) w[31-8*b-:8] = m[4*i+b];
      wr(CPU_MSG_CTRL, {
         16'(frame + 7),
         8'(i < n - 1 ? 4 : m.size() - 4 * i),
         mode,
         slot >= 0 ? 2'(slot) : 2'd0,
         1'b0,
         slot >= 0,
         i == n - 1,
         i == 0
         });
      poll_free();
      wr(CPU_DATA, w);
    end
  endtask

  task poll_free();
    bit [31:0] d = 0;
    for (int i = 0; i < 20000 && d == 0; i++) rd(CPU_FIFO_LVL, d);
    sb.chk(d != 0, "CPU FIFO has room");
  endtask
endclass
