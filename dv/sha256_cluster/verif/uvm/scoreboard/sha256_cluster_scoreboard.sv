// File: sha256_cluster_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình cụm băm: chia đoạn SVPL, HMAC theo keyslot, số block; hàng đợi kết quả mong đợi theo thứ tự chấp nhận.
class cl_res extends uvm_object;
  `uvm_object_utils(cl_res)
  bit [ 31:0] meta;  // như RES_META với valid = 1
  bit [ 31:0] frame;
  bit [ 31:0] len;
  bit [ 31:0] chunk;
  bit [255:0] dg;
  bit         any_len;  // message lỗi: LEN và CHUNK không quy định
  function new(string name = "cl_res");
    super.new(name);
  endfunction
endclass

class sha256_cluster_scoreboard extends dv_scoreboard;
  `uvm_component_utils(sha256_cluster_scoreboard)
  uvm_analysis_imp #(apb_item, sha256_cluster_scoreboard) apb_imp;
  typedef byte unsigned bytes_t[$];
  sha256_cluster_config       cfg;
  cl_res                      exp                                  [$];
  bytes_t                     key                                  [4];
  int unsigned                n_blocks;  // PERF_BLOCKS mong đợi
  bit                   [1:0] irq_en;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void write(apb_item t);
    if (t.slverr) return;
    if (t.write && t.addr == IRQ_EN) irq_en = t.wdata[1:0];
  endfunction

  function cl_res mk_res(bit [31:0] fid, bit [15:0] stream, bit [1:0] mode, bit hm, bit err);
    cl_res r = cl_res::type_id::create("r");
    r.meta = {1'b1, 11'd0, err, hm, mode, stream};
    r.frame = fid;
    r.any_len = err;
    exp.push_back(r);
    return r;
  endfunction

  function void expect_err(bit [31:0] frame, bit [15:0] stream, bit [1:0] mode, bit hm);
    void'(mk_res(frame, stream, mode, hm, 1));
  endfunction

  // slot < 0: không HMAC
  function void expect_msg(bytes_t m, bit [31:0] frame, bit [15:0] stream, bit [1:0] mode,
                           int slot);
    cl_res r;
    bytes_t c;
    int unsigned n = (mode == 0 || m.size() == 0) ? 1 : (m.size() + 4095) / 4096;
    for (int unsigned i = 0; i < n; i++) begin
      r = mk_res(frame, stream, mode, slot >= 0, 0);
      r.chunk = {15'd0, i == n - 1, 16'(i)};
      if (mode == 0) begin
        r.len = m.size();
        r.dg  = slot >= 0 ? hmac(key[slot], m) : sha256(m);
        n_blocks += (m.size() + 8) / 64 + 1 + (slot >= 0);
      end else begin
        c = {
          8'h53, 8'h56, 8'h50, 8'h4C, 8'h00, 8'h00, 8'(i >> 8), 8'(i)
        };  // "SVPL" và chỉ số đoạn
        for (int unsigned k = 4096 * i; k < m.size() && k < 4096 * (i + 1); k++) c.push_back(m[k]);
        r.len = c.size() - 8;
        r.dg  = sha256(c);
        n_blocks += (c.size() + 8) / 64 + 1;
      end
    end
  endfunction
endclass
